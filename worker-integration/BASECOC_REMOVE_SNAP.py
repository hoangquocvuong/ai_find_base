"""Remove SNAP from the existing BASECOC web or Android project."""
import argparse
from pathlib import Path
import re
import shutil

def replace_once(source, old, new=''):
    if source.count(old) != 1:
        raise ValueError(f'Expected one match: {old[:90]}')
    return source.replace(old, new, 1)

def web(source):
    source, count = re.subn(r'<style>\s*#snapStudio\{.*?(?=</body></html>`)', '', source, flags=re.S)
    if count != 1 or 'getUserMedia' in source:
        raise ValueError('Could not isolate the SNAP camera block')
    for old, new in [
        (', #ai-snap', ''),
        ('let snapSelected=false;', ''),
        ("if(snapSelected)x.setRequestHeader('X-AI-Snap','1');", ''),
        ('load(f,auto=true,isSnap=false)', 'load(f,auto=true)'),
        ('snapSelected=isSnap;', ''),
        (' + (req.headers.get("X-AI-Snap") === "1" ? "&snap=1" : "")', ''),
    ]:
        source = replace_once(source, old, new)
    return source

def manifest(source):
    source = re.sub(r'(?m)^\s*<uses-permission android:name="android.permission.CAMERA" />\n', '\n', source)
    return re.sub(r'(?m)^\s*<uses-feature android:name="android.hardware.camera(?:\.[a-z]+)?" android:required="false" />\n', '\n', source)

def activity(source):
    source = re.sub(r'(?m)^import (?:android.Manifest|android.content.pm.PackageManager|android.webkit.PermissionRequest)\n', '', source)
    source, camera = re.subn(r'    private var cameraRequest: PermissionRequest\? = null.*?(?=    private var chooser:)', '', source, flags=re.S)
    source, callbacks = re.subn(r'            override fun onPermissionRequest\(.*?(?=            override fun onShowFileChooser)', '', source, flags=re.S)
    source = replace_once(source, '        cameraRequest?.deny()\n        cameraRequest = null\n')
    if camera != 1 or callbacks != 1 or 'cameraRequest' in source or 'onShowFileChooser' not in source:
        raise ValueError('Unexpected Android camera implementation')
    return source

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('platform', choices=('web', 'android'))
    parser.add_argument('project', type=Path)
    args = parser.parse_args()
    if args.platform == 'web':
        files = [(args.project / 'src/worker.android.decodefix.js', web)]
    else:
        root = args.project / 'app/src/main'
        files = [(root / 'AndroidManifest.xml', manifest),
                 (root / 'java/com/cocbase/aifinder/MainActivity.kt', activity)]
    updates = []
    for path, transform in files:
        backup = path.with_name(path.name + '.before-remove-snap')
        if backup.exists():
            raise ValueError(f'Backup already exists: {backup}')
        original = path.read_bytes()
        source = original.decode('utf-8-sig')
        crlf = '\r\n' in source
        updated = transform(source.replace('\r\n', '\n'))
        if crlf:
            updated = updated.replace('\n', '\r\n')
        updates.append((path, backup, updated.encode('utf-8-sig' if original.startswith(b'\xef\xbb\xbf') else 'utf-8')))
    for path, backup, _ in updates:
        shutil.copy2(path, backup)
    for path, _, updated in updates:
        path.write_bytes(updated)
    print(f'SNAP_REMOVED_{args.platform.upper()}')

if __name__ == '__main__':
    main()
