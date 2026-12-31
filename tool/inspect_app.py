#!/usr/bin/env python3
"""Looks inside a built app for what Apple and the iPhone need.

Usage: inspect_app.py Runner.app [--signed]. With --signed, also checks what the App Store
signature allows. Prints no team id and no certificate. Runs on a Mac.
"""
import pathlib
import plistlib
import subprocess
import sys

BUNDLE = 'com.colorqr4u.app'
app = pathlib.Path(sys.argv[1])
problems = []


def check(good, text):
    print('ok     ' if good else 'PROBLEM', text)
    if not good:
        problems.append(text)


def run(*command):
    return subprocess.run(command, capture_output=True).stdout


info = plistlib.loads((app / 'Info.plist').read_bytes())
check(info['CFBundleIdentifier'] == BUNDLE, 'bundle id')
check(info['CFBundleDisplayName'] == 'Color QR 4u', 'name under the icon')
check(info['UIDeviceFamily'] == [1], 'for iPhone')
check(info.get('ITSAppUsesNonExemptEncryption') is False, 'answer about encryption')
for key in ('NSCameraUsageDescription', 'NSMicrophoneUsageDescription',
            'NSPhotoLibraryUsageDescription', 'NSPhotoLibraryAddUsageDescription'):
    check(bool(info.get(key)), key)
check((app / 'PrivacyInfo.xcprivacy').exists(), 'privacy manifest')

# The build hooks of these packages put their C and C++ code here.
parts = {x.stem.lower(): x for x in (app / 'Frameworks').glob('*.framework')}
print('  frameworks:', sorted(parts))
for name in ('fzx', 'mldsa'):
    found = next((x for stem, x in parts.items() if name in stem), None)
    check(found is not None, f'native code of {name}')
    if found:
        check('arm64' in run('lipo', '-archs', str(found / found.stem)).decode(), f'{name} runs on an iPhone')

if '--signed' in sys.argv:
    data = run('codesign', '-d', '--entitlements', '-', '--xml', str(app))
    have = plistlib.loads(data) if data.strip() else {}
    full = have.get('application-identifier', '')
    print('  entitlements:', sorted(have))
    # Also what the Keychain needs to keep the signing key.
    check(full.endswith('.' + BUNDLE), 'application-identifier')
    check(not have.get('get-task-allow'), 'not a test signature')
    profile = app / 'embedded.mobileprovision'
    check(profile.exists(), 'profile inside')
    if profile.exists():
        allowed = plistlib.loads(run('security', 'cms', '-D', '-i', str(profile)))
        check(allowed['Entitlements'].get('application-identifier') == full, 'profile is for this id')
        check('ProvisionedDevices' not in allowed, 'profile is for the store')

if problems:
    print('::error::The app is not ready: ' + '; '.join(problems))
sys.exit(bool(problems))
