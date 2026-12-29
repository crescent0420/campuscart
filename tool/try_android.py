#!/usr/bin/env python3
"""Tries a finished Android app on the phone or emulator that adb is connected to.

    python3 tool/try_android.py campuscart-1.0.0.apk pictures

It installs the app and uses it as a guest, with the live site's data. It
changes nothing there. A picture of every screen goes into the folder.
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as xml
from pathlib import Path

APP = 'io.github.crescent0420.campuscart'
apk, folder = sys.argv[1], Path(sys.argv[2])
folder.mkdir(parents=True, exist_ok=True)


def adb(*command, text=True):
    return subprocess.run(['adb', *command], check=True, capture_output=True, text=text, timeout=180).stdout


def ask(*command):
    """For commands that change nothing. The line to a virtual phone sometimes
    drops for a moment (adb then ends with 255), so this asks again."""
    for _ in range(5):
        try:
            return adb(*command)
        except subprocess.CalledProcessError as error:
            print(f'{command} ended with {error.returncode}: {error.stderr.strip()[-300:]}', flush=True)
            time.sleep(2)
            adb('wait-for-device')
    sys.exit('The phone no longer answers.')


def on_screen():
    """Everything a screen reader would find: its words and where it is."""
    try:
        adb('shell', 'uiautomator', 'dump', '/sdcard/screen.xml')
        nodes = xml.fromstring(adb('exec-out', 'cat', '/sdcard/screen.xml')).iter('node')
    except (subprocess.CalledProcessError, xml.ParseError):
        return []  # the screen was still moving
    found = []
    for node in nodes:
        words = ' '.join(filter(None, (node.get('text'), node.get('content-desc'), node.get('hint'))))
        if words:
            found.append((words.replace('\n', ' '), [int(n) for n in re.findall(r'\d+', node.get('bounds'))]))
    return found


def wait_for(words, seconds=60):
    end = time.monotonic() + seconds
    while True:
        screen = on_screen()
        for text, place in screen:
            if words in text:
                return place
        if time.monotonic() > end:
            picture('not-found')
            sys.exit(f'"{words}" did not appear. On the screen: {[text for text, _ in screen]}')
        time.sleep(1)


def tap(words):
    left, top, right, bottom = wait_for(words)
    adb('shell', 'input', 'tap', str((left + right) // 2), str((top + bottom) // 2))


def picture(name):
    time.sleep(3)  # photos and movements finish first
    (folder / f'{name}.png').write_bytes(adb('exec-out', 'screencap', '-p', text=False))


def step(words):
    print('ok:', words, flush=True)


adb('install', '-r', apk)
step('the app installs')

adb('logcat', '-c')
adb('shell', 'am', 'start', '-W', '-n', f'{APP}/.MainActivity')
wait_for('Find what you need on campus', 120)
# A phone that has just started may not be on the internet yet. The app then
# says so, and a person would press "Try again".
for _ in range(12):
    if not any('This page did not load' in words for words, _ in on_screen()):
        break
    print('the phone is not online yet, trying again', flush=True)
    tap('Try again')
    time.sleep(10)
wait_for('RWF')
picture('1-browse')
step('it opens and shows items from the live site')

tap('RWF')
wait_for('Condition')
picture('2-item')
step('an item opens')

adb('shell', 'input', 'keyevent', 'KEYCODE_BACK')
wait_for('Find what you need on campus')
step("the phone's back button goes back")

tap('Sell')
wait_for('Forgot password')
picture('3-sign-in')
step('selling asks a guest to sign in')

crashes = [line for line in ask('logcat', '-d').splitlines() if 'FATAL EXCEPTION' in line or f'ANR in {APP}' in line]
if crashes or not ask('shell', 'pidof', APP).strip():
    sys.exit(f'The app stopped: {crashes}')
step('the app never stopped')
