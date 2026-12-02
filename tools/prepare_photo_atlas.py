"""Pack the existing WebP files unchanged for the optional offline atlas."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PART_LIMIT = 6 * 1024 * 1024
RELEASE_TAG = 'atlante-foto-v1'
PREFIX = 'assets/photos/'


def prepare(output, manifest_path, apk=None):
    catalogue = ROOT / 'assets/italic/species_photos_v1.json'
    photos = json.loads(catalogue.read_text(encoding='utf-8'))['photos']
    output.mkdir(parents=True, exist_ok=True)
    parts, index, buffer = [], {}, bytearray()

    def flush():
        if not buffer:
            return
        name = f'italic-atlas-{len(parts) + 1:02}.bin'
        (output / name).write_bytes(buffer)
        parts.append({'file': name, 'bytes': len(buffer),
                      'sha256': hashlib.sha256(buffer).hexdigest()})
        buffer.clear()

    def pack(read):
        for photo in sorted(photos, key=lambda p: p['asset']):
            asset = photo['asset']
            if not re.fullmatch(r'assets/photos/[0-9a-f]{24}\.webp', asset):
                raise ValueError(f'Invalid photo asset: {asset}')
            if asset in index:
                continue
            data = read(asset)
            if (not 0 < len(data) <= PART_LIMIT or len(data) != photo['bytes']
                    or hashlib.sha256(data).hexdigest() != photo['sha256']):
                raise ValueError(f'Invalid photo bytes: {asset}')
            if buffer and len(buffer) + len(data) > PART_LIMIT:
                flush()
            index[asset.removeprefix(PREFIX)] = [len(parts), len(buffer), len(data)]
            buffer.extend(data)
        flush()

    if apk:
        with zipfile.ZipFile(apk) as archive:
            pack(lambda asset: archive.read('assets/flutter_assets/' + asset))
    else:
        pack(lambda asset: (ROOT / asset).read_bytes())
    version = hashlib.sha256(''.join(p['sha256'] for p in parts).encode()).hexdigest()[:16]
    manifest = {'schemaVersion': 1, 'releaseTag': RELEASE_TAG,
                'version': version, 'bytes': sum(p['bytes'] for p in parts),
                'parts': parts, 'photos': index}
    blob = json.dumps(manifest, separators=(',', ':')) + '\n'
    manifest_path.write_text(blob, encoding='utf-8')
    (output / 'manifest.json').write_text(blob, encoding='utf-8')
    (output / 'credits.json').write_bytes(catalogue.read_bytes())
    print(f'{len(index)} photos, {len(parts)} verified parts, {manifest["bytes"]} bytes')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--manifest', type=Path,
                        default=ROOT / 'assets/italic/photo_atlas_v1.json')
    parser.add_argument('--apk', type=Path, help='Read the unchanged assets from a previous APK')
    args = parser.parse_args()
    prepare(args.output, args.manifest, args.apk)
