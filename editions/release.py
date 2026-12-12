"""Prepare/review/apply edition releases. This tool never commits or pushes."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import tomllib

import generate as g


def git(repo, *args):
    return subprocess.check_output(['git', '-C', str(repo), *args]).decode().strip()


def allowed(path, version):
    if path in ('pack.toml', 'CHANGELOG.md', 'releases/current.json', f'releases/{version}.json'):
        return True
    for edition in g.EDITIONS:
        prefix = f'editions/{edition}/'
        if path.startswith(prefix):
            g.safe_path(path[len(prefix):])
            return True
    raise ValueError('Unapproved publication namespace')


def validate_alias(payload, version):
    if not re.fullmatch(r'\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?',version):
        raise ValueError('Invalid release version')
    expected = payload['editions/player/pack.toml'].decode().replace('file = "index.toml"', 'file = "editions/player/index.toml"').encode()
    if payload['pack.toml'] != expected:
        raise ValueError('Stable endpoint must exactly alias the approved Player pack')
    manifests = [tomllib.loads(payload[f'editions/{e}/pack.toml'].decode()) for e in g.EDITIONS]
    if any(p['version'] != version for p in manifests) or manifests[0]['versions'] != manifests[1]['versions']:
        raise ValueError('Edition release/loader versions disagree')
    record=json.loads(payload[f'releases/{version}.json'])
    if record['version'] != version or any(payload.get(path) is None or g.digest(payload[path]) != sha for path,sha in record['paths'].items()):
        raise ValueError('Release record checksum mismatch')


def snapshot(root):
    result = {}
    total = 0
    for file in Path(root).rglob('*'):
        if g.linked(file):
            raise ValueError('Linked release input rejected')
        if file.is_file():
            total += file.stat().st_size
            if total > g.TOTAL_LIMIT:
                raise ValueError('Release input exceeds 512 MiB budget')
            name = file.relative_to(root).as_posix()
            if any(re.match(r'(?i)web_server\.json($|\.)', part) for part in file.parts):
                raise ValueError('Sensitive release path rejected before reading')
            result[name] = file.read_bytes()
    return result


def expected_publication(repo, payload, version, base):
    existing = git(repo, 'ls-tree', '-r', '--name-only', base, '--', 'editions/player', 'editions/server').splitlines()
    paths = set(payload) | set(existing)
    entries = []
    for name in sorted(paths):
        allowed(name, version)
        new = g.digest(payload[name]) if name in payload else None
        old_exists = subprocess.run(['git', '-C', str(repo), 'cat-file', '-e', f'{base}:{name}'], capture_output=True).returncode == 0
        old = g.digest(subprocess.check_output(['git', '-C', str(repo), 'show', f'{base}:{name}'])) if old_exists else None
        if old != new:
            entries.append({'path': name, 'sha256': new})
    return entries


def prepare(candidates, output, repo):
    repo, candidates, output = Path(repo).resolve(), Path(candidates).resolve(), Path(output).resolve()
    if output.exists() or repo == output or repo in output.parents or output in repo.parents:
        raise ValueError('Use a new release directory outside the repository')
    base = git(repo, 'rev-parse', 'HEAD')
    payload, inventories, changes = {}, {}, {}
    version = None
    for edition in g.EDITIONS:
        root = candidates / edition
        g.validate(root)
        manifest = tomllib.loads((root / 'pack.toml').read_text(encoding='utf-8'))
        current = manifest['version']
        if not re.fullmatch(r'\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?', current) or (version and version != current):
            raise ValueError('Edition versions must agree and be explicit SemVer')
        version = current
        review = json.loads((candidates / '_review' / (edition + '.inventory.json')).read_bytes())
        inventories[edition] = review['inventory']
        draft = json.loads((candidates / '_review' / (edition + '.draft.json')).read_bytes())
        changes[edition] = draft['changes']
        payload.update({f'editions/{edition}/{p}': data for p, data in snapshot(root).items()})
    old_version = tomllib.loads((repo / 'pack.toml').read_text(encoding='utf-8'))['version']
    if tuple(map(int, version.split('-')[0].split('.'))) <= tuple(map(int, old_version.split('-')[0].split('.'))):
        raise ValueError('Normal release version must advance; use a pinned client rollback for older versions')
    current_record = repo / 'releases/current.json'
    if current_record.exists():
        previous = json.loads(current_record.read_bytes())
        prior = json.loads((repo / previous['record']).read_bytes())
        for edition in g.EDITIONS:
            before = {x['file']: x['sha256'] for x in prior['inventories'][edition]}
            after = {x['file']: x['sha256'] for x in inventories[edition]}
            changes[edition] = {'added': sorted(after.keys() - before.keys()), 'removed': sorted(before.keys() - after.keys()), 'changed': sorted(n for n in before.keys() & after.keys() if before[n] != after[n])}
    for edition in g.EDITIONS:
        prefix=f'editions/{edition}/'
        old_paths=git(repo,'ls-tree','-r','--name-only',base,'--',f'editions/{edition}').splitlines()
        changed_files=[]
        for path in sorted(set(old_paths) | {p for p in payload if p.startswith(prefix)}):
            if path.endswith(('pack.toml','index.toml','.pw.toml')): continue
            old=subprocess.run(['git','-C',str(repo),'show',f'{base}:{path}'],capture_output=True)
            if path not in payload or old.returncode or old.stdout != payload[path]: changed_files.append(path[len(prefix):])
        changes[edition]['configuration_and_resources']=changed_files
    alias = payload['editions/player/pack.toml'].decode()
    alias = alias.replace('file = "index.toml"', 'file = "editions/player/index.toml"')
    payload['pack.toml'] = alias.encode()  # stable root endpoint remains a Player entry point
    changelog = [f'# Pantarei {version}', '', f'Base revision: {base}', '']
    for edition, delta in changes.items():
        changelog += [f'## {edition.title()}', '']
        for kind in ('added', 'removed', 'changed'):
            changelog += [f'{kind.title()}: ' + (', '.join(delta[kind]) or 'none'), '']
        changelog += ['Configuration/resources: ' + (', '.join(delta['configuration_and_resources']) or 'none'), '']
    payload['CHANGELOG.md'] = ('\n'.join(changelog)).encode()
    record = {'version': version, 'baseCommit': base, 'inventories': inventories, 'changes': changes, 'serverProvisional': True, 'paths': {p: g.digest(b) for p, b in sorted(payload.items())}}
    payload[f'releases/{version}.json'] = g.json_bytes(record)
    payload['releases/current.json'] = g.json_bytes({'version': version, 'record': f'releases/{version}.json'})
    validate_alias(payload, version)
    if sum(map(len, payload.values())) > g.TOTAL_LIMIT:
        raise ValueError('Release exceeds existing 512 MiB budget')
    publication = expected_publication(repo, payload, version, base)
    approval = {'schema': 2, 'kind': 'pantarei-editions-release', 'approvedBy': None, 'approvedAt': None, 'baseline': None, 'version': version, 'baseCommit': base, 'bundleSha256': g.digest(g.json_bytes({p: g.digest(b) for p, b in sorted(payload.items())})), 'publication': publication}
    output.mkdir(parents=True)
    for name, data in payload.items():
        allowed(name, version)
        file = output / 'tree' / name; file.parent.mkdir(parents=True, exist_ok=True); file.write_bytes(data)
    (output / 'approval-draft.json').write_bytes(g.json_bytes(approval))
    return approval


def apply(bundle, approval_path, repo):
    repo, bundle = Path(repo).resolve(), Path(bundle).resolve()
    approval = json.loads(Path(approval_path).read_bytes())
    if approval.get('schema') != 2 or approval.get('kind') != 'pantarei-editions-release' or not all(str(approval.get(k) or '').strip() for k in ('approvedBy', 'approvedAt', 'baseline')):
        raise ValueError('Explicit human release approval required; drafts cannot publish R4')
    base = git(repo, 'rev-parse', 'HEAD')
    if base != approval['baseCommit'] or git(repo, 'diff', '--cached', '--name-only'):
        raise ValueError('HEAD changed or unrelated staged changes exist')
    remote = git(repo, 'ls-remote', '--exit-code', 'origin', 'refs/heads/main').split()[0]
    if remote != base:
        raise ValueError('Remote main changed; stop and review')
    payload = snapshot(bundle / 'tree')
    for edition in g.EDITIONS:
        g.validate(bundle / 'tree' / 'editions' / edition)
    for name in payload:
        allowed(name, approval['version'])
    validate_alias(payload, approval['version'])
    actual_hash = g.digest(g.json_bytes({p: g.digest(b) for p, b in sorted(payload.items())}))
    expected = expected_publication(repo, payload, approval['version'], base)
    if approval['bundleSha256'] != actual_hash or approval['publication'] != expected:
        raise ValueError('Approved paths/hashes do not match release')
    # Reject unrelated dirty targets; accept already-applied approved bytes for a retry.
    for entry in expected:
        dest = repo / entry['path']
        if g.linked(dest) or any(g.linked(p) for p in dest.parents):
            raise ValueError('Linked publication target')
        if dest.is_file():
            now = g.file_hash(dest)
            old = subprocess.run(['git', '-C', str(repo), 'show', f'{base}:{entry["path"]}'], capture_output=True)
            if now != entry['sha256'] and (old.returncode or now != g.digest(old.stdout)):
                raise ValueError('Unrelated dirty publication target: ' + entry['path'])
    for entry in expected:
        dest = repo / entry['path']
        if entry['sha256'] is None:
            if dest.exists():
                dest.unlink()
        else:
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(payload[entry['path']])
    paths = [e['path'] for e in expected]
    for offset in range(0, len(paths), 40):
        git(repo, 'add', '--', *paths[offset:offset+40])
    staged = git(repo, '-c', 'core.quotepath=false', 'diff', '--cached', '--name-only').splitlines()
    if sorted(staged) != sorted(paths):
        raise ValueError('Unexpected staged paths; no commit performed')
    for entry in expected:
        if entry['sha256'] is not None and g.digest(subprocess.check_output(['git', '-C', str(repo), 'show', ':' + entry['path']])) != entry['sha256']:
            raise ValueError('Staged bytes differ from approval; no commit performed')
    return {'staged': len(paths), 'commitPerformed': False, 'pushPerformed': False}


def rollback(repo, commit, edition='player'):
    if edition not in g.EDITIONS or not re.fullmatch(r'[a-f0-9]{40}', commit):
        raise ValueError('Use a full commit SHA and supported edition')
    # Inspect path metadata before reading any historical blob. Never read a credential.
    paths = git(repo, 'ls-tree', '-r', '--name-only', commit).splitlines()
    if any(re.search(r'(?i)(^|/)web_server\.json($|\.)', p) for p in paths):
        raise ValueError('Rollback commit contains compromised configuration; forbidden')
    endpoint = f'editions/{edition}/pack.toml'
    if endpoint not in paths:
        if edition != 'player' or 'pack.toml' not in paths:
            raise ValueError('Edition absent from rollback commit')
        endpoint = 'pack.toml'
    return {'commit': commit, 'edition': edition, 'packUrl': f'https://raw.githubusercontent.com/tryywey/Pantarei/{commit}/{endpoint}'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo', type=Path, default=g.REPO)
    sub = parser.add_subparsers(dest='action', required=True)
    p = sub.add_parser('prepare'); p.add_argument('--candidates', type=Path, required=True); p.add_argument('--output', type=Path, required=True)
    p = sub.add_parser('apply'); p.add_argument('--bundle', type=Path, required=True); p.add_argument('--approval', type=Path, required=True)
    p = sub.add_parser('rollback'); p.add_argument('--commit', required=True); p.add_argument('--edition', choices=g.EDITIONS, default='player')
    args = parser.parse_args()
    try:
        result = prepare(args.candidates, args.output, args.repo) if args.action == 'prepare' else apply(args.bundle, args.approval, args.repo) if args.action == 'apply' else rollback(args.repo, args.commit, args.edition)
        print(json.dumps(result, indent=2))
    except (ValueError, OSError, KeyError, subprocess.CalledProcessError) as exc:
        parser.exit(1, 'Release rejected: ' + str(exc) + '\n')
