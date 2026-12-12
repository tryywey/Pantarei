"""Small offline fixtures; generate editions from a synthetic repository only."""
import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('edition_generator', ROOT / 'editions/generate.py')
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)


class EditionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='pantarei-edition-fixture-')
        self.root = Path(self.temp.name)
        self.repo = self.root / 'repo'
        for name in ('mods', 'config', 'defaultconfigs', 'kubejs/config', 'resourcepacks', 'shaderpacks'):
            (self.repo / name).mkdir(parents=True, exist_ok=True)
        self.write('mods/shared.pw.toml', 'name = "Shared"\nfilename = "shared.jar"\nside = "both"\n\n[download]\nhash-format = "sha256"\nhash = "{}"\nurl = "https://example.invalid/shared.jar"\n\n[update.modrinth]\nmod-id = "shared"\nversion = "1"\n'.format('a' * 64))
        self.write('mods/client.pw.toml', 'name = "Client"\nfilename = "client-only.jar"\nside = "client"\n\n[download]\nhash-format = "sha256"\nhash = "{}"\nurl = "https://example.invalid/client.jar"\n'.format('b' * 64))
        self.write('mods/direct.jar', 'direct-content')
        self.write('config/demo-client.toml', 'personal = true\n')
        self.write('config/demo-server.toml', 'gameplay = true\n')
        self.write('defaultconfigs/demo.toml', 'default = true\n')
        self.write('kubejs/config/demo.js', 'console.info("only a synthetic script")\n')
        self.write('resourcepacks/demo.zip', 'resource')
        self.write('resourcepacks/demo.zip.rpo', 'sidecar')
        self.write('shaderpacks/demo.zip', 'shader')
        self.write('options.txt', 'synthetic options')
        self.policy_path = self.root / 'policy.json'
        self.policy = {
            'schema': 1,
            'server_exclude': ['client-only.jar'],
            'server_skip': ['options.txt', 'resourcepacks/*', 'shaderpacks/*', 'config/*-client.*'],
            'preserve': ['config/*-client.*'],
            'include': {},
            'exclude': {},
        }
        self.save_policy()
        self.rebuild_index()

    def tearDown(self):
        size = sum(p.stat().st_size for p in self.root.rglob('*') if p.is_file())
        self.assertLess(size, 2 * 1024**2)
        self.temp.cleanup()

    def write(self, name, text):
        path = self.repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(text.encode())

    def save_policy(self):
        self.policy_path.write_bytes(g.json_bytes(self.policy))

    def rebuild_index(self):
        paths = []
        for folder in ('mods', 'config', 'defaultconfigs', 'kubejs', 'resourcepacks', 'shaderpacks'):
            root = self.repo / folder
            if root.exists():
                paths.extend(p.relative_to(self.repo).as_posix() for p in root.rglob('*') if p.is_file())
        if (self.repo / 'options.txt').is_file():
            paths.append('options.txt')
        lines = ['hash-format = "sha256"', '']
        for path in sorted(set(paths)):
            data = (self.repo / path).read_bytes()
            lines += ['[[files]]', 'file = ' + g.quoted(path), 'hash = ' + g.quoted(g.digest(data))]
            if path.endswith('.pw.toml'):
                lines.append('metafile = true')
            lines.append('')
        index = ('\n'.join(lines) + '\n').encode()
        (self.repo / 'index.toml').write_bytes(index)
        pack = f'name = "Pantarei"\nauthor = "tryywey"\nversion = "0.5.1"\npack-format = "packwiz:1.1.0"\n\n[index]\nfile = "index.toml"\nhash-format = "sha256"\nhash = "{g.digest(index)}"\n\n[versions]\nminecraft = "1.21.1"\nneoforge = "21.1.265"\n'
        (self.repo / 'pack.toml').write_text(pack, encoding='utf-8')

    def generate(self, name='out', editions=g.EDITIONS, **kwargs):
        output = self.root / name
        g.generate(self.policy_path, editions, output, repo=self.repo, **kwargs)
        return output

    def mod_filenames(self, root):
        return {tomllib.loads(p.read_text(encoding='utf-8'))['filename'] for p in (root / 'mods').glob('*.pw.toml')}

    def test_player_and_server_membership(self):
        output = self.generate()
        player = self.mod_filenames(output / 'player')
        server = self.mod_filenames(output / 'server')
        self.assertEqual(player, {'shared.jar', 'client-only.jar', 'direct.jar'})
        self.assertEqual(server, {'shared.jar', 'direct.jar'})

    def test_direct_jar_filtering_uses_metadata_no_binary_copy(self):
        output = self.generate()
        for edition in g.EDITIONS:
            self.assertFalse(list((output / edition).rglob('*.jar')))
        direct = tomllib.loads((output / 'player/mods' / (g.digest(b'direct-content')[:24] + '.pw.toml')).read_text())
        self.assertEqual(direct['filename'], 'direct.jar')
        self.assertIn('/main/mods/direct.jar', direct['download']['url'])

    def test_personal_config_and_server_filter(self):
        output = self.generate()
        player = tomllib.loads((output / 'player/index.toml').read_text())
        flags = {e['file']: e.get('preserve', False) for e in player['files']}
        self.assertTrue(flags['config/demo-client.toml'])
        self.assertFalse(flags['config/demo-server.toml'])
        self.assertIn('config/demo-client.toml', flags)
        server = tomllib.loads((output / 'server/index.toml').read_text())
        server_files = {e['file'] for e in server['files']}
        self.assertNotIn('config/demo-client.toml', server_files)
        self.assertNotIn('options.txt', server_files)
        self.assertNotIn('resourcepacks/demo.zip', server_files)
        self.assertIn('config/demo-server.toml', server_files)

    def test_existing_metadata_and_update_pin_retained(self):
        output = self.generate()
        self.assertEqual((output / 'player/mods/shared.pw.toml').read_bytes(), (self.repo / 'mods/shared.pw.toml').read_bytes())
        parsed = tomllib.loads((output / 'player/mods/shared.pw.toml').read_text())
        self.assertEqual(parsed['update']['modrinth']['version'], '1')

    def test_sidecars_are_never_distributed(self):
        output = self.generate()
        for edition in g.EDITIONS:
            self.assertFalse(list((output / edition).rglob('*.zip.rpo')))
            self.assertNotIn('resourcepacks/demo.zip.rpo', (output / edition / 'index.toml').read_text())

    def test_deterministic_manifests(self):
        first = self.generate('first')
        second = self.generate('second')
        a = {p.relative_to(first).as_posix(): p.read_bytes() for p in first.rglob('*') if p.is_file()}
        b = {p.relative_to(second).as_posix(): p.read_bytes() for p in second.rglob('*') if p.is_file()}
        self.assertEqual(a, b)
        for edition in g.EDITIONS:
            g.validate(first / edition)

    def test_index_tampering_rejected(self):
        output = self.generate()
        (output / 'player/config/demo-server.toml').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'hash mismatch'):
            g.validate(output / 'player')

    def test_sensitive_and_traversal_paths_rejected(self):
        for name in ('kubejs/config/web_server.json', 'config/WEB_SERVER.JSON', 'kubejs/config/web_server.json.bak', 'config/../../secret', 'config\\secret'):
            with self.assertRaises(ValueError):
                g.safe_path(name)
        self.assertEqual(g.safe_path('config/demo-server.toml'), 'config/demo-server.toml')

    def test_duplicate_mod_filename_rejected(self):
        self.write('mods/duplicate.pw.toml', 'name = "Duplicate"\nfilename = "shared.jar"\nside = "both"\n[download]\nhash-format = "sha256"\nhash = "{}"\nurl = "https://example.invalid/shared.jar"\n'.format('c' * 64))
        self.rebuild_index()
        with self.assertRaisesRegex(ValueError, 'Duplicate mod filename'):
            g.generate(self.policy_path, ('player',), self.root / 'duplicate', repo=self.repo)

    def test_repository_hash_tampering_rejected(self):
        (self.repo / 'config/demo-server.toml').write_bytes(b'tampered')
        with self.assertRaisesRegex(ValueError, 'Published file hash mismatch'):
            g.generate(self.policy_path, ('player',), self.root / 'tamper', repo=self.repo)

    def test_output_overlap_rejected(self):
        for target in (self.repo / 'generated-editions', self.root / 'repo/sub'):
            with self.assertRaisesRegex(ValueError, 'outside'):
                g.generate(self.policy_path, ('player',), target, repo=self.repo)

    def test_unicode_resource_filename(self):
        self.write('resourcepacks/\u00a71GUI sample.zip', 'small synthetic resource')
        self.rebuild_index()
        output = self.generate('unicode')
        g.validate(output / 'player')

    def test_draft_has_no_manual_approval_and_server_changes(self):
        output = self.generate()
        draft = json.loads((output / '_review/server.draft.json').read_text())
        self.assertIsNone(draft['approvedBy'])
        self.assertIsNone(draft['baseline'])
        self.assertFalse(draft['publicationReady'])
        self.assertIn('client-only.jar', draft['changes']['removed'])
        self.assertTrue(all(p['path'].startswith('editions/server/') for p in draft['publication']))

    def test_metadata_side_client_filtered_even_without_policy_name(self):
        mods = g.load_repo(self.repo)[1]
        self.policy['server_exclude'] = []
        self.save_policy()
        selected = g.select(self.policy, mods, 'server')
        self.assertNotIn('client-only.jar', {m['filename'] for m in selected})

    def test_include_and_exclude_overrides(self):
        mods = g.load_repo(self.repo)[1]
        self.policy['exclude'] = {'player': ['shared.jar']}
        self.policy['include'] = {'server': ['client-only.jar']}
        self.save_policy()
        player = {m['filename'] for m in g.select(self.policy, mods, 'player')}
        server = {m['filename'] for m in g.select(self.policy, mods, 'server')}
        self.assertNotIn('shared.jar', player)
        self.assertIn('direct.jar', player)
        self.assertIn('client-only.jar', server)

    def test_unknown_include_override_rejected(self):
        mods = g.load_repo(self.repo)[1]
        self.policy['include'] = {'player': ['missing.jar']}
        self.save_policy()
        with self.assertRaisesRegex(ValueError, 'Unknown edition override'):
            g.select(self.policy, mods, 'player')

    def test_direct_jar_verify_artifacts(self):
        output = self.root / 'verify'
        g.generate(self.policy_path, ('player',), output, verify_artifacts=True, repo=self.repo)
        self.assertTrue((output / 'player/index.toml').is_file())


if __name__ == '__main__':
    unittest.main(verbosity=2)
