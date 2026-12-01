"""Fetch pinned portable runtimes, verifying publisher hashes before extraction."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import posixpath
import shutil
import tarfile
import urllib.request
import zipfile


def prepare(platform, destination, manifest):
    destination.mkdir(parents=True, exist_ok=True)
    sources = json.loads(manifest.read_text(encoding='utf-8'))
    prefix = 'mac-' if platform == 'Mac' else 'windows-'
    for source in sources:
        if not source['platform'].startswith(prefix):
            continue
        archive = destination / source['name']
        if not archive.exists():
            with urllib.request.urlopen(source['url'], timeout=90) as response, archive.open('wb') as out:
                shutil.copyfileobj(response, out)
        if hashlib.sha256(archive.read_bytes()).hexdigest() != source['sha256']:
            raise ValueError('Runtime checksum mismatch: ' + source['name'])
        arm = source['platform'].endswith(('aarch64', 'arm64'))
        output = destination / (prefix + ('arm64' if arm else 'x64'))
        output.mkdir(exist_ok=True)
        if archive.name.endswith('.zip'):
            with zipfile.ZipFile(archive) as z:
                for name in z.namelist():
                    if PurePosixPath(name).is_absolute() or '..' in PurePosixPath(name).parts:
                        raise ValueError('Unsafe ZIP path')
                z.extractall(output)
        else:
            with tarfile.open(archive) as tar:
                for member in tar:
                    name = PurePosixPath(member.name)
                    if name.is_absolute() or '..' in name.parts or name.parts[0] != 'python':
                        raise ValueError('Unsafe runtime path')
                    if member.isdir():
                        continue
                    if not (member.isfile() or member.issym() or member.islnk()):
                        raise ValueError('Unsupported archive entry')
                    if member.issym():
                        target = posixpath.normpath(posixpath.join(str(name.parent), member.linkname))
                        if not target.startswith('python/') or '..' in PurePosixPath(target).parts:
                            raise ValueError('Unsafe runtime link')
                    path = output.joinpath(*name.parts)
                    path.parent.mkdir(parents=True, exist_ok=True)
                    with tar.extractfile(member) as content, path.open('wb') as out:
                        shutil.copyfileobj(content, out)
                    path.chmod(member.mode if not member.issym() else 0o755)
        print(source['platform'], 'verified and extracted', flush=True)
    (destination / 'runtime-sources.json').write_text(json.dumps(sources, indent=2), encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--platform', choices=['Mac', 'Windows'], required=True)
    parser.add_argument('--destination', type=Path, required=True)
    args = parser.parse_args()
    prepare(args.platform, args.destination, Path(__file__).with_name('desktop_runtime_sources.json'))
