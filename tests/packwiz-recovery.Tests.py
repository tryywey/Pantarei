"""Exercise real Packwiz on tiny local fixtures; no Minecraft or full pack download."""
import hashlib
import http.server
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import threading
import urllib.request


def sha(data):
    return hashlib.sha256(data).hexdigest()


def main():
    with tempfile.TemporaryDirectory(prefix='pantarei-packwiz-test-') as temp:
        root = Path(temp); host = root / 'host'; host.mkdir(); game = root / 'game'; game.mkdir()
        backend = root / 'packwiz-installer-0.5.14.jar'
        request = urllib.request.Request('https://github.com/packwiz/packwiz-installer/releases/download/v0.5.14/packwiz-installer.jar', headers={'User-Agent': 'PantareiSyntheticRecoveryTest/1.0'})
        with urllib.request.urlopen(request, timeout=45) as response, backend.open('wb') as out:
            while chunk := response.read(65536):
                out.write(chunk)
                if out.tell() > 5 * 1024**2:
                    raise ValueError('Backend download exceeds bounded fixture budget')
        assert sha(backend.read_bytes()) == 'c9f646908d340d84773948a9a7d98bc1dae250d35e1016dc6e2b8459760b5598', 'Backend release checksum changed'

        class Handler(http.server.SimpleHTTPRequestHandler):
            def __init__(self, *args, **kwargs):
                super().__init__(*args, directory=str(host), **kwargs)

            def log_message(self, *args):
                pass

        server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True); thread.start()
        url = f'http://127.0.0.1:{server.server_port}/pack.toml'

        def publish(files, version):
            lines = ['hash-format = "sha256"', '']
            for name, data in sorted(files.items()):
                lines += ['[[files]]', f'file = {json.dumps(name)}', f'hash = "{sha(data)}"']
                if name == 'config/personal.json':
                    lines += ['preserve = true']
                lines += ['']
                file = host / name; file.parent.mkdir(parents=True, exist_ok=True); file.write_bytes(data)
            index = ('\n'.join(lines) + '\n').encode(); (host / 'index.toml').write_bytes(index)
            (host / 'pack.toml').write_text(f'name = "Synthetic only"\nversion = "{version}"\npack-format = "packwiz:1.1.0"\n[index]\nfile = "index.toml"\nhash-format = "sha256"\nhash = "{sha(index)}"\n[versions]\nminecraft = "1.21.1"\nneoforge = "21.1.265"\n', encoding='utf-8', newline='\n')

        def update():
            command = ['java', '-Djava.awt.headless=true', '-cp', str(backend), 'link.infra.packwiz.installer.Main', '-g', '--multimc-folder', str(root / 'no-launcher'), '-s', 'client', url]
            result = subprocess.run(command, cwd=game, capture_output=True, timeout=45)
            return result.returncode, (result.stdout + result.stderr).decode(errors='replace')

        try:
            (game / 'mods').mkdir(); (game / 'mods/manual-flashback.jar').write_bytes(b'unmanaged synthetic marker')
            (game / 'saves').mkdir(); (game / 'saves/keep.dat').write_bytes(b'player world marker')
            publish({'mods/managed.jar': b'managed-v1', 'config/personal.json': b'default'}, '1.0.0')
            code, log = update()
            if code:
                raise AssertionError('Initial synthetic update failed: ' + log[-1600:])
            (game / 'config/personal.json').write_bytes(b'user preference')
            publish({'mods/replacement.jar': b'managed-v2', 'config/personal.json': b'new default'}, '1.0.1')
            # Simulate interrupted/incomplete transport with a missing required payload.
            (host / 'mods/replacement.jar').unlink()
            code, log = update()
            assert code != 0, 'Incomplete update must fail closed'
            assert (game / 'packwiz.json').exists(), 'Retain Packwiz recovery manifest'
            (host / 'mods/replacement.jar').write_bytes(b'managed-v2')
            code, log = update()
            if code:
                raise AssertionError('Packwiz retry failed: ' + log[-1600:])
            assert (game / 'mods/replacement.jar').read_bytes() == b'managed-v2'
            assert not (game / 'mods/managed.jar').exists()
            assert (game / 'mods/manual-flashback.jar').read_bytes() == b'unmanaged synthetic marker'
            assert (game / 'config/personal.json').read_bytes() == b'user preference'
            assert (game / 'saves/keep.dat').read_bytes() == b'player world marker'
            print(json.dumps({'backend': 'official packwiz-installer v0.5.14', 'backend_sha256': sha(backend.read_bytes()), 'unmanaged_mod_survives': True, 'removed_managed_mod_propagates': True, 'failed_update_retry_recovers': True, 'personal_config_and_world_survive': True, 'fixture_bytes': sum(p.stat().st_size for p in root.rglob('*') if p.is_file())}, indent=2))
        finally:
            server.shutdown(); server.server_close(); thread.join(timeout=5)


if __name__ == '__main__':
    main()
