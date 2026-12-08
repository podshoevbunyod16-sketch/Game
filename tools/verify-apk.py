"""Check the produced package, not just the Gradle exit status. No Android SDK needed."""
import sys
import json
import hashlib
import zipfile
from pathlib import Path

apk = Path(sys.argv[1] if len(sys.argv) > 1 else 'android/app/build/outputs/apk/debug/app-debug.apk')
with zipfile.ZipFile(apk) as package:
    assert 'AndroidManifest.xml' in package.namelist()
    assert 'classes.dex' in package.namelist()
    for abi in ('arm64-v8a', 'x86_64'):
        assert package.read(f'lib/{abi}/libsandstorm_core.so')[:4] == b'\x7fELF', f'missing native library for {abi}'
    manifest = json.loads(package.read('assets/game/runtime-manifest.json'))
    for entry in manifest['files']:
        data = package.read('assets/game/' + entry['file'])
        assert len(data) == entry['bytes'], entry['file']
        assert hashlib.sha256(data).hexdigest() == entry['sha256'], entry['file']
    assert not any('/node_modules/' in name or '/.git/' in name or '.keystore' in name for name in package.namelist())
print(f'APK OK: {apk.name}, {apk.stat().st_size} bytes, 2 native ABIs, complete verified offline runtime')
