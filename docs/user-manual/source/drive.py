"""Drives the ChemCal app on the emulator to capture manual screenshots.

usage: python drive.py <command> [args...]
  dump                       print visible elements (class, text, desc, bounds)
  tap <text-or-desc>         tap the first element whose text/desc contains it
  tapn <text> <n>            tap the n-th (0-based) match
  tapxy <x> <y>              tap coordinates
  field <label> <text>       tap the edit field whose text/hint/desc contains label, type text
  type <text>                type into the focused field
  clear                      select-all + delete in focused field
  back                       system back
  hide                       hide keyboard
  shot <name>                save screenshot to shots/<name>.png
  reset                      clear app data and relaunch
"""
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

ADB = r'C:\Users\Unknown\AppData\Local\Android\Sdk\platform-tools\adb.exe'
PKG = 'com.chemcal.chemcal'
HERE = os.path.dirname(os.path.abspath(__file__))


def adb(*args, binary=False):
    out = subprocess.run([ADB, *args], capture_output=True)
    return out.stdout if binary else out.stdout.decode('utf-8', 'replace')


def nodes():
    root = None
    for _ in range(8):
        xml = adb('exec-out', 'uiautomator', 'dump', '/dev/tty')
        xml = xml[xml.find('<?xml'):xml.rfind('</hierarchy>') + len('</hierarchy>')]
        try:
            root = ET.fromstring(xml)
            if any(n.get('content-desc') or n.get('text') for n in root.iter('node')):
                break
        except ET.ParseError:
            pass
        time.sleep(1)
    if root is None:
        raise SystemExit('could not read the screen')
    for n in root.iter('node'):
        b = re.findall(r'\d+', n.get('bounds', ''))
        if len(b) != 4:
            continue
        x1, y1, x2, y2 = map(int, b)
        yield {
            'cls': n.get('class', '').split('.')[-1],
            'text': n.get('text', ''),
            'desc': n.get('content-desc', ''),
            'hint': n.get('hint', ''),
            'center': ((x1 + x2) // 2, (y1 + y2) // 2),
            'bounds': (x1, y1, x2, y2),
        }


def find(label, n=0, edit=False):
    hits = []
    for node in nodes():
        hay = ' '.join([node['text'], node['desc'], node['hint']])
        if label in hay and (not edit or node['cls'] == 'EditText'):
            hits.append(node)
    if len(hits) <= n:
        raise SystemExit(f'not found: {label!r} (#{n}); {len(hits)} matches')
    return hits[n]


def tap_xy(x, y):
    adb('shell', 'input', 'tap', str(x), str(y))
    time.sleep(0.8)


def type_text(text):
    escaped = "'" + text.replace(' ', '%s').replace("'", "'\\''") + "'"
    adb('shell', 'input', 'text', escaped)
    time.sleep(0.6)


def main():
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == 'dump':
        for node in nodes():
            if node['text'] or node['desc'] or node['hint'] or node['cls'] == 'EditText':
                print(node['cls'], repr(node['text']), repr(node['desc']), repr(node['hint']), node['bounds'])
    elif cmd == 'tap':
        tap_xy(*find(args[0])['center'])
    elif cmd == 'tapexact':
        # tap the n-th element whose text or desc equals the label exactly
        n = int(args[1]) if len(args) > 1 else 0
        hits = [x for x in nodes() if args[0] in (x['text'], x['desc'])]
        if len(hits) <= n:
            raise SystemExit(f'not found exactly: {args[0]!r} (#{n}); {len(hits)} matches')
        tap_xy(*hits[n]['center'])
    elif cmd == 'tapn':
        tap_xy(*find(args[0], int(args[1]))['center'])
    elif cmd == 'tapxy':
        tap_xy(int(args[0]), int(args[1]))
    elif cmd == 'field':
        node = find(args[0], edit=True)
        tap_xy(*node['center'])
        type_text(args[1])
    elif cmd == 'fieldn':
        # n-th edit field whose text/hint contains label: clear it, then type
        node = find(args[0], int(args[1]), edit=True)
        tap_xy(*node['center'])
        adb('shell', 'input', 'keyevent', '123')  # move to end
        for _ in range(max(len(node['text']), 1) + 2):
            adb('shell', 'input', 'keyevent', '67')
        type_text(args[2])
    elif cmd == 'type':
        type_text(args[0])
    elif cmd == 'clear':
        adb('shell', 'input', 'keycombination', '113', '29')  # ctrl+a
        adb('shell', 'input', 'keyevent', '67')
        time.sleep(0.4)
    elif cmd == 'back':
        adb('shell', 'input', 'keyevent', '4')
        time.sleep(0.8)
    elif cmd == 'hide':
        # Back closes the keyboard, but only press it while the keyboard is
        # actually showing, or it would navigate away instead.
        for _ in range(3):
            shown = 'mInputShown=true' in adb('shell', 'dumpsys', 'input_method')
            if not shown:
                break
            adb('shell', 'input', 'keyevent', '4')
            time.sleep(0.8)
    elif cmd == 'shot':
        os.makedirs(os.path.join(HERE, 'shots'), exist_ok=True)
        time.sleep(0.8)
        png = adb('exec-out', 'screencap', '-p', binary=True)
        path = os.path.join(HERE, 'shots', args[0] + '.png')
        open(path, 'wb').write(png)
        print('saved', path)
    elif cmd == 'reset':
        adb('shell', 'pm', 'clear', PKG)
        adb('shell', 'am', 'start', '-W', '-n', PKG + '/.MainActivity')
        time.sleep(3)
    else:
        raise SystemExit('unknown command ' + cmd)


if __name__ == '__main__':
    main()
