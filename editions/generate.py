"""Generate Player/Server Packwiz editions directly from the published repository.

No frozen inventory lock, manual evidence bundle or approval manifest is required.
The current repository is the source of truth; policy.json only describes side filtering.
"""
from __future__ import annotations

import argparse
import fnmatch
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import tempfile
import tomllib
from urllib.parse import quote, unquote

REPO = Path(__file__).resolve().parent.parent
EDITIONS = ('player', 'server')
CANDIDATE_LIMIT = 16 * 1024**3
TOTAL_LIMIT = 16 * 1024**3
DEFAULT_SERVER_SKIP = [
    'options.txt', 'resourcepacks/*', 'shaderpacks/*', 'bivrik/*', 'CustomSkinLoader/*',
    'config/*-client.*', 'config/*_client.*', 'config/handycam.json', 'config/cameraoverhaul.toml',
    'config/sodium*', 'config/reeses_sodium_options.json', 'config/iris*', 'config/flashback*',
    'config/BetterPlayerLocatorBar/*', 'config/ambientsounds*', 'config/badoptimizations*',
    'config/continuity*', 'config/lambdynamiclights*', 'config/optiboxes*',
]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def file_hash(path, algorithm='sha256'):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, algorithm).hexdigest()


def linked(path):
    return Path(path).is_symlink() or (Path(path).exists() and bool(getattr(Path(path).lstat(), 'st_file_attributes', 0) & 0x400))


def json_bytes(value):
    return (json.dumps(value, sort_keys=True, indent=2, ensure_ascii=True) + '\n').encode()


def safe_path(name):
    parts = PurePosixPath(name).parts
    if not name or '\\' in name or re.search(r'[:"\x00-\x1f]', name) or name.startswith('/') or any(p in ('.', '..') for p in name.split('/')):
        raise ValueError('Unsafe candidate path')
    if any(re.match(r'(?i)web_server\.json($|\.)', p) for p in parts):
        raise ValueError('Sensitive path rejected without reading contents')
    if parts[0] not in ('mods', 'config', 'defaultconfigs', 'kubejs', 'resourcepacks', 'shaderpacks', 'bivrik', 'CustomSkinLoader', 'options.txt', 'pack.toml', 'index.toml'):
        raise ValueError('Unsupported distribution path')
    return name


def is_sidecar(name):
    return bool(re.search(r'(?i)\.zip\.rpo$', name))


def quoted(value):
    return json.dumps(value, ensure_ascii=False)


def metadata(artifact, side):
    """Build a Packwiz metafile for a direct-hosting artifact; never copy the JAR."""
    download = artifact['download']
    if not download['url'].startswith('https://') or download['hash'].lower() != artifact['hashes'][download['hash_format']].lower():
        raise ValueError('Invalid download identity')
    text = f'name = {quoted(artifact["filename"])}\nfilename = {quoted(artifact["filename"])}\nside = {quoted(side)}\n\n[download]\nhash-format = {quoted(download["hash_format"])}\nhash = {quoted(download["hash"].lower())}\nurl = {quoted(download["url"])}\n'
    if download.get('project_id'):
        text += f'\n[update.modrinth]\nmod-id = {quoted(download["project_id"])}\nversion = {quoted(download["version_id"])}\n'
    return text.encode()


def load_policy(policy_path):
    path = Path(policy_path).resolve()
    policy = json.loads(path.read_text(encoding='utf-8-sig'))
    if policy.get('schema') != 1:
        raise ValueError('Unsupported edition policy schema')
    for key in ('server_exclude', 'preserve'):
        if not isinstance(policy.get(key), list):
            raise ValueError('Edition policy requires ' + key)
    return policy


def load_repo(repo):
    """Read and verify the live published repository state."""
    repo = Path(repo).resolve()
    pack_path = repo / 'pack.toml'
    index_path = repo / 'index.toml'
    pack = tomllib.loads(pack_path.read_text(encoding='utf-8'))
    versions = pack.get('versions') or {}
    for field in ('minecraft', 'neoforge'):
        if not isinstance(versions.get(field), str) or not versions[field]:
            raise ValueError('Missing pack loader version: ' + field)
    if not re.fullmatch(r'\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?', str(pack.get('version', ''))):
        raise ValueError('Use an explicit semantic release version')
    if pack.get('index', {}).get('file') != 'index.toml' or pack.get('index', {}).get('hash') != file_hash(index_path):
        raise ValueError('Published pack index checksum mismatch')
    index = tomllib.loads(index_path.read_text(encoding='utf-8'))
    mods = []
    files = []
    names = set()
    for entry in index.get('files', []):
        path = safe_path(entry['file'])
        if is_sidecar(path):
            # Prism launcher sidecars are never edition content.
            continue
        source = repo / path
        if not source.is_file():
            raise ValueError('Indexed file missing from repository: ' + path)
        if linked(source) or any(linked(p) for p in source.parents):
            raise ValueError('Linked repository file rejected: ' + path)
        if file_hash(source) != entry['hash']:
            raise ValueError('Published file hash mismatch: ' + path)
        if path.startswith('mods/'):
            if path.endswith('.pw.toml'):
                text = source.read_text(encoding='utf-8-sig')
                parsed = tomllib.loads(text)
                filename = str(parsed.get('filename', ''))
                if not filename or '/' in filename or '\\' in filename or filename in ('.', '..'):
                    raise ValueError('Invalid metadata filename: ' + path)
                if filename.casefold() in names:
                    raise ValueError('Duplicate mod filename: ' + filename)
                names.add(filename.casefold())
                download = parsed.get('download') or {}
                hash_format = str(download.get('hash-format', '')).lower()
                hash_value = str(download.get('hash', '')).lower()
                if hash_format not in ('sha1', 'sha256', 'sha512', 'md5') or not re.fullmatch(r'[a-f0-9]+', hash_value):
                    raise ValueError('Invalid download identity: ' + path)
                mods.append({'filename': filename, 'metadata_path': path, 'metadata': text, 'side': str(parsed.get('side', 'both')).lower(), 'hash_format': hash_format, 'hash': hash_value, 'bytes': None})
            elif path.endswith('.jar'):
                if path.rsplit('/', 1)[1].casefold() in names:
                    raise ValueError('Duplicate mod filename: ' + path)
                names.add(path.rsplit('/', 1)[1].casefold())
                data = source.read_bytes()
                mods.append({'filename': path.rsplit('/', 1)[1], 'metadata_path': None, 'metadata': None, 'side': 'both', 'hash_format': 'sha256', 'hash': digest(data), 'bytes': len(data)})
            else:
                raise ValueError('Unsupported mod entry: ' + path)
        else:
            files.append({'path': path, 'data': source.read_bytes()})
    return pack, mods, files


def select(policy, mods, edition):
    if edition not in EDITIONS:
        raise ValueError('Only Player and Server are supported')
    by_name = {m['filename']: m for m in mods}
    selected = set(by_name)
    excluded = set(policy.get('server_exclude', []))
    if edition == 'server':
        selected.difference_update(excluded)
        selected = {n for n in selected if by_name[n]['side'] != 'client'}
    include = set(policy.get('include', {}).get(edition, []))
    if not include <= by_name.keys():
        raise ValueError('Unknown edition override')
    selected.update(include)
    selected.difference_update(policy.get('exclude', {}).get(edition, []))
    return [by_name[n] for n in sorted(selected)]


def is_preserved(path, patterns):
    personal = any(fnmatch.fnmatchcase(path.lower(), p.lower()) for p in patterns)
    return personal and not (path.startswith('defaultconfigs/') or re.search(r'-server\.|/(server|common)\.', path))


def edition_files(policy, files, edition):
    patterns = policy.get('server_skip', DEFAULT_SERVER_SKIP)
    for item in files:
        if edition == 'server' and any(fnmatch.fnmatchcase(item['path'].lower(), p.lower()) for p in patterns):
            continue
        yield item


def changes(mods, selected):
    all_names = {m['filename'] for m in mods}
    selected_names = {m['filename'] for m in selected}
    return {'added': sorted(selected_names - all_names), 'removed': sorted(all_names - selected_names), 'changed': []}


def build(policy, mods, files, edition, version, pack):
    if not re.fullmatch(r'\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?', version):
        raise ValueError('Use an explicit semantic release version')
    selected = select(policy, mods, edition)
    payload = {}
    entries = []
    for artifact in selected:
        safe_path('mods/' + artifact['filename'])
        if artifact['metadata_path']:
            path = artifact['metadata_path']
            data = artifact['metadata'].encode()
            inventory_hash = artifact['hash']
            hash_format = artifact['hash_format']
            byte_count = artifact['bytes']
        else:
            path = 'mods/' + artifact['hash'][:24] + '.pw.toml'
            artifact['hashes'] = {'sha256': artifact['hash']}
            artifact['download'] = {'url': 'https://raw.githubusercontent.com/tryywey/Pantarei/main/mods/' + quote(artifact['filename']), 'hash_format': 'sha256', 'hash': artifact['hash']}
            data = metadata(artifact, 'both')
            inventory_hash = artifact['hash']
            hash_format = 'sha256'
            byte_count = artifact['bytes']
        if path in payload:
            raise ValueError('Colliding mod metadata path')
        payload[path] = data
        entries.append({'file': path, 'hash': digest(data), 'metafile': True})
    for item in edition_files(policy, files, edition):
        path = safe_path(item['path'])
        if path in payload:
            raise ValueError('Duplicate candidate destination')
        payload[path] = item['data']
        entry = {'file': path, 'hash': digest(item['data'])}
        if is_preserved(path, policy['preserve']):
            entry['preserve'] = True
        entries.append(entry)
    entries.sort(key=lambda x: x['file'])
    lines = ['hash-format = "sha256"', '']
    for entry in entries:
        lines += ['[[files]]', 'file = ' + quoted(entry['file']), 'hash = ' + quoted(entry['hash'])]
        for flag in ('metafile', 'preserve'):
            if entry.get(flag):
                lines.append(flag + ' = true')
        lines.append('')
    payload['index.toml'] = ('\n'.join(lines) + '\n').encode()
    index_hash = digest(payload['index.toml'])
    versions = pack['versions']
    payload['pack.toml'] = (f'name = "Pantarei {edition.title()}"\nauthor = {quoted(pack.get("author", "tryywey"))}\nversion = {quoted(version)}\npack-format = {quoted(pack.get("pack-format", "packwiz:1.1.0"))}\n\n[index]\nfile = "index.toml"\nhash-format = "sha256"\nhash = "{index_hash}"\n\n[versions]\nminecraft = {quoted(versions["minecraft"])}\nneoforge = {quoted(versions["neoforge"])}\n').encode()
    inventory = [{'file': a['filename'], 'sha256': a['hash'], 'hash_format': a['hash_format'], 'bytes': a['bytes']} for a in selected]
    content = digest(json_bytes({'inventory': inventory, 'files': {p: digest(b) for p, b in sorted(payload.items())}}))
    delta = changes(mods, selected)
    draft = {'schema': 2, 'kind': 'pantarei-edition-draft', 'approvedBy': None, 'baseline': None, 'publicationReady': False, 'source': 'repository', 'version': version, 'edition': edition, 'membership': [a['filename'] for a in selected], 'changes': delta, 'sourceContentSha256': content, 'publication': [{'path': f'editions/{edition}/{p}', 'sha256': digest(data)} for p, data in sorted(payload.items())], 'inventory': inventory}
    review = {'edition': edition, 'mod_count': len(selected), 'candidate_bytes': sum(map(len, payload.values())), 'installer_download_bytes': 0, 'content_sha256': content, 'inventory': inventory, 'warnings': ['Server classification is provisional functional packaging, not a runtime certification.']}
    return payload, draft, review


def validate(root):
    root = Path(root)
    index = tomllib.loads((root / 'index.toml').read_text(encoding='utf-8'))
    pack = tomllib.loads((root / 'pack.toml').read_text(encoding='utf-8'))
    if pack['index']['hash'] != file_hash(root / 'index.toml'):
        raise ValueError('Pack index checksum mismatch')
    seen, destinations = set(), set()
    for entry in index['files']:
        path = safe_path(entry['file'])
        if is_sidecar(path):
            raise ValueError('Resource-pack sidecar in edition')
        if path in seen or file_hash(root / path) != entry['hash']:
            raise ValueError('Duplicate entry or index hash mismatch')
        seen.add(path)
        destination = path
        if entry.get('metafile'):
            meta = tomllib.loads((root / path).read_text(encoding='utf-8'))
            if re.search(r'(?i)web_server\.json', unquote(meta.get('download', {}).get('url', ''))):
                raise ValueError('Sensitive historical download rejected')
            destination = str(PurePosixPath(path).parent / meta['filename'])
            safe_path(destination)
        if destination in destinations:
            raise ValueError('Duplicate installer destination')
        destinations.add(destination)
    actual = {p.relative_to(root).as_posix() for p in root.rglob('*') if p.is_file()}
    if actual != seen | {'pack.toml', 'index.toml'}:
        raise ValueError('Unindexed candidate file')
    if any(is_sidecar(name) for name in actual):
        raise ValueError('Resource-pack sidecar in edition')


def generate(policy_path, editions, output=None, verify_artifacts=False, version=None, repo=None):
    repo = Path(repo or REPO).resolve()
    policy = load_policy(policy_path)
    pack, mods, files = load_repo(repo)
    version = version or str(pack['version'])
    if not re.fullmatch(r'\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?', version):
        raise ValueError('Use an explicit semantic release version')
    selected = {e: select(policy, mods, e) for e in editions}
    estimates = {}
    for edition in editions:
        copied = sum(len(item['data']) for item in edition_files(policy, files, edition))
        estimates[edition] = copied + 4096 * len(selected[edition]) + 2 * 1024**2
        if estimates[edition] > CANDIDATE_LIMIT:
            raise ValueError('Edition preflight exceeds the 16 GiB candidate limit')
    if sum(estimates.values()) > TOTAL_LIMIT:
        raise ValueError('All-edition preflight exceeds the 16 GiB total limit')
    if output is None:
        return {e: {'mod_count': len(selected[e]), 'estimated_candidate_bytes': estimates[e], 'full_jars_copied': 0} for e in editions}
    if verify_artifacts:
        for artifact in mods:
            if artifact['metadata_path']:
                continue
            path = repo / 'mods' / artifact['filename']
            if not path.is_file() or linked(path) or digest(path.read_bytes()) != artifact['hash']:
                raise ValueError('Direct JAR identity mismatch: ' + artifact['filename'])
    raw_output = Path(output).absolute()
    if any(linked(p) for p in [raw_output, *raw_output.parents]):
        raise ValueError('Linked output rejected')
    output = raw_output.resolve()
    if output.exists() or output == repo or repo in output.parents or output in repo.parents:
        raise ValueError('Output must be a new directory outside the published repository')
    output.parent.mkdir(parents=True, exist_ok=True)
    stage = Path(tempfile.mkdtemp(prefix='pantarei-editions-', dir=str(output.parent)))
    reviews = {}
    try:
        for edition in editions:
            payload, draft, review = build(policy, mods, files, edition, version, pack)
            root = stage / edition
            for name, data in sorted(payload.items()):
                target = root / safe_path(name)
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(data)
            validate(root)
            subprocess.run(['powershell.exe', '-NoProfile', '-File', str(Path(__file__).with_name('validate.ps1')), '-Candidate', str(root), '-Policy', str(Path(policy_path).resolve())], check=True, capture_output=True)
            review_dir = stage / '_review'; review_dir.mkdir(exist_ok=True)
            (review_dir / (edition + '.draft.json')).write_bytes(json_bytes(draft))
            (review_dir / (edition + '.inventory.json')).write_bytes(json_bytes(review))
            reviews[edition] = review
        if sum(p.stat().st_size for p in stage.rglob('*') if p.is_file()) > TOTAL_LIMIT:
            raise ValueError('Output exceeds the 16 GiB total limit')
        if stage.resolve().parent != output.parent or not stage.name.startswith('pantarei-editions-') or output.exists():
            raise ValueError('Output changed or staging move escaped its validated parent')
        stage.rename(output)
    finally:
        if stage.exists():
            if stage.resolve().parent != output.parent or linked(stage) or not stage.name.startswith('pantarei-editions-'):
                raise ValueError('Unsafe temporary cleanup')
            shutil.rmtree(stage)
    return {e: {k: v for k, v in review.items() if k in ('mod_count', 'candidate_bytes', 'installer_download_bytes', 'content_sha256')} for e, review in reviews.items()}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--policy', type=Path, default=Path(__file__).with_name('policy.json'))
    parser.add_argument('--repo', type=Path, default=REPO)
    parser.add_argument('--edition', choices=(*EDITIONS, 'all'), default='all')
    parser.add_argument('--version', default=None)
    parser.add_argument('--output', type=Path, help='New external candidate directory; omit for metadata-only preflight')
    parser.add_argument('--verify-artifacts', action='store_true', help='Hash direct JARs read-only; never copy them')
    args = parser.parse_args()
    try:
        print(json.dumps(generate(args.policy, EDITIONS if args.edition == 'all' else (args.edition,), args.output, args.verify_artifacts, args.version, args.repo), indent=2))
    except (ValueError, OSError, KeyError, subprocess.CalledProcessError) as exc:
        parser.exit(1, 'Edition generation rejected: ' + str(exc) + '\n')
