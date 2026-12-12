import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'editions'))
import generate as g
import release as r

spec = importlib.util.spec_from_file_location('fixtures', ROOT / 'editions/tests/editions.Tests.py')
fixtures = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fixtures)


class ReleaseTests(unittest.TestCase):
    write = fixtures.EditionTests.write
    save_policy = fixtures.EditionTests.save_policy
    rebuild_index = fixtures.EditionTests.rebuild_index

    def setUp(self):
        fixtures.EditionTests.setUp(self)
        self.release_repo = self.root / 'release-repo'
        self.release_repo.mkdir()
        (self.release_repo / 'pack.toml').write_bytes(('name = "Pantarei"\nauthor = "tryywey"\nversion = "0.5.1"\npack-format = "packwiz:1.1.0"\n\n[index]\nfile = "index.toml"\nhash-format = "sha256"\nhash = "' + '0' * 64 + '"\n\n[versions]\nminecraft = "1.21.1"\nneoforge = "21.1.265"\n').encode())
        subprocess.run(['git', 'init', '-q', '-b', 'main', str(self.release_repo)], check=True)
        r.git(self.release_repo, 'config', 'user.email', 'fixture@example.invalid')
        r.git(self.release_repo, 'config', 'user.name', 'Synthetic Fixture')
        r.git(self.release_repo, 'config', 'core.autocrlf', 'false')
        r.git(self.release_repo, 'add', '--', 'pack.toml')
        r.git(self.release_repo, 'commit', '-q', '-m', 'synthetic baseline')
        self.base = r.git(self.release_repo, 'rev-parse', 'HEAD')
        self.origin = self.root / 'origin.git'
        subprocess.run(['git', 'init', '-q', '--bare', str(self.origin)], check=True)
        r.git(self.release_repo, 'remote', 'add', 'origin', str(self.origin))
        r.git(self.release_repo, 'push', '-q', 'origin', 'main')
        self.candidates = self.root / 'candidates'
        g.generate(self.policy_path, g.EDITIONS, self.candidates, version='0.5.2', repo=self.repo)
        self.bundle = self.root / 'bundle'
        self.draft = r.prepare(self.candidates, self.bundle, self.release_repo)

    def tearDown(self):
        self.temp.cleanup()

    def approve(self):
        approval = dict(self.draft, approvedBy='synthetic fixture only', approvedAt='2026-12-07', baseline='synthetic')
        path = self.root / 'approval.json'
        path.write_bytes(g.json_bytes(approval))
        return path

    def test_draft_version_changelog_and_stable_alias(self):
        self.assertIsNone(self.draft['approvedBy'])
        self.assertIn('Pantarei 0.5.2', (self.bundle / 'tree/CHANGELOG.md').read_text())
        self.assertIn('editions/player/index.toml', (self.bundle / 'tree/pack.toml').read_text())
        with self.assertRaisesRegex(ValueError, 'human release approval'):
            r.apply(self.bundle, self.bundle / 'approval-draft.json', self.release_repo)

    def test_scoped_apply_preserves_unrelated_file_and_commits_nothing(self):
        (self.release_repo / 'unrelated.txt').write_text('keep')
        result = r.apply(self.bundle, self.approve(), self.release_repo)
        self.assertFalse(result['commitPerformed'])
        self.assertFalse(result['pushPerformed'])
        self.assertEqual(r.git(self.release_repo, 'rev-parse', 'HEAD'), self.base)
        self.assertEqual((self.release_repo / 'unrelated.txt').read_text(), 'keep')
        self.assertEqual(set(r.git(self.release_repo, 'diff', '--cached', '--name-only').splitlines()), {e['path'] for e in self.draft['publication']})
        # Leave the fixture index clean for the next test without a hard reset.
        r.git(self.release_repo, 'read-tree', 'HEAD')

    def test_tampered_bundle_rejected_without_staging(self):
        original = (self.bundle / 'tree/CHANGELOG.md').read_bytes()
        try:
            (self.bundle / 'tree/CHANGELOG.md').write_text('tampered')
            with self.assertRaisesRegex(ValueError, 'paths/hashes|Release record checksum'):
                r.apply(self.bundle, self.approve(), self.release_repo)
            self.assertFalse(r.git(self.release_repo, 'diff', '--cached', '--name-only'))
        finally:
            (self.bundle / 'tree/CHANGELOG.md').write_bytes(original)

    def test_unrelated_staging_rejected(self):
        (self.release_repo / 'unrelated.txt').write_text('keep')
        r.git(self.release_repo, 'add', '--', 'unrelated.txt')
        with self.assertRaisesRegex(ValueError, 'staged changes'):
            r.apply(self.bundle, self.approve(), self.release_repo)
        self.assertFalse((self.release_repo / 'editions/player').exists())
        r.git(self.release_repo, 'read-tree', 'HEAD')

    def test_remote_drift_rejected_before_apply(self):
        tree = r.git(self.release_repo, 'rev-parse', 'HEAD^{tree}')
        drift = r.git(self.release_repo, 'commit-tree', tree, '-p', self.base, '-m', 'drift')
        r.git(self.release_repo, 'push', '-q', '--force', 'origin', drift + ':refs/heads/main')
        try:
            with self.assertRaisesRegex(ValueError, 'Remote main changed'):
                r.apply(self.bundle, self.approve(), self.release_repo)
            self.assertFalse((self.release_repo / 'editions/player').exists())
        finally:
            r.git(self.release_repo, 'push', '-q', '--force', 'origin', self.base + ':refs/heads/main')

    def test_rollback_refuses_compromised_tree_without_reading_credential(self):
        marker = self.release_repo / 'kubejs/config/web_server.json'
        marker.parent.mkdir(parents=True)
        marker.write_text('synthetic marker only')
        r.git(self.release_repo, 'add', '-f', '--', 'kubejs/config/web_server.json')
        r.git(self.release_repo, 'commit', '-q', '-m', 'synthetic compromised tree')
        compromised = r.git(self.release_repo, 'rev-parse', 'HEAD')
        try:
            with self.assertRaisesRegex(ValueError, 'compromised configuration'):
                r.rollback(self.release_repo, compromised)
            self.assertIn(self.base + '/pack.toml', r.rollback(self.release_repo, self.base)['packUrl'])
        finally:
            r.git(self.release_repo, 'update-ref', 'HEAD', self.base)
            r.git(self.release_repo, 'read-tree', 'HEAD')
            marker.unlink(missing_ok=True)

    def test_version_must_advance(self):
        candidates = self.root / 'old-candidates'
        g.generate(self.policy_path, g.EDITIONS, candidates, version='0.5.1', repo=self.repo)
        with self.assertRaisesRegex(ValueError, 'must advance'):
            r.prepare(candidates, self.root / 'old-bundle', self.release_repo)


if __name__ == '__main__':
    unittest.main(verbosity=2)
