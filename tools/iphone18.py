"""Drives Vastra's test hooks on an iPhone without a jailbreak, over USB. Needs pymobiledevice3, Developer Mode, and a
copy of the app signed for development (get-task-allow): only then can its data folder be reached.

    python tools/iphone18.py probe                    is the phone there, and does the developer connection work?
    python tools/iphone18.py steps.txt [folder]       run steps; pictures and the hook log go to the folder (shots/)

Steps, one a line:
    launch              start Vastra afresh with the hooks on
    front | away        bring Vastra to the front as it is | open Settings, which sends Vastra to the background
    cmd <hook?args>     run a hook (see App/Diag.swift)
    waitfor <s> <regex> wait until a log line since the last cmd, launch, front or away matches; else stop
    shot <name> [wait]  picture of the screen, taken only while Vastra is in front (nothing else is ever photographed)
    sleep <s> | # comment
Afterwards the hooks are switched off again and their files removed; the app is closed.
"""
import asyncio
import os
import re
import sys
import time

from pymobiledevice3.lockdown import create_using_usbmux
from pymobiledevice3.remote.userspace_tunnel import UserspaceRsdTunnel
from pymobiledevice3.services.dvt.instruments.dvt_provider import DvtProvider
from pymobiledevice3.services.dvt.instruments.process_control import ProcessControl
from pymobiledevice3.services.dvt.instruments.screenshot import Screenshot
from pymobiledevice3.services.house_arrest import HouseArrestService

BID = "com.cobradarsh.vastra"
ELSEWHERE = "com.apple.Preferences"
CACHES = "/Library/Caches/"
MARK, CMD, LOG = CACHES + "vs-diag", CACHES + "vs-diag-cmd", CACHES + "vs-diag.log"


class Phone:
    def __init__(self, pc, shots, files, out):
        self.pc, self.shots, self.files, self.out = pc, shots, files, out
        self.mark = 0

    async def log(self):
        try:
            return (await self.files.get_file_contents(LOG)).decode("utf-8", "replace").splitlines()
        except Exception:
            return []

    async def start(self, bundle, **how):
        # The first launch after an install can fail once.
        for go in range(3):
            try:
                return await self.pc.launch(bundle, **how)
            except Exception as e:
                print("  launch failed:", type(e).__name__, str(e)[:160])
                await asyncio.sleep(2)
        raise SystemExit("could not open " + bundle + " (is the phone unlocked?)")

    async def in_front(self):
        phases = [l for l in await self.log() if " phase " in l or " launch " in l]
        return bool(phases) and " phase active" in phases[-1]

    async def wait(self, seconds, want):
        end = time.time() + seconds
        while time.time() < end:
            for l in (await self.log())[self.mark:]:
                if re.search(want, l):
                    print("  " + l[:260])
                    return True
            await asyncio.sleep(0.5)
        return False

    async def cmd(self, hook):
        before = len(await self.log())
        self.mark = before
        await self.files.set_file_contents(CMD + ".new", (hook + "\n").encode())
        await self.files.rename(CMD + ".new", CMD)
        for _ in range(40):
            if len(await self.log()) > before:
                return
            await asyncio.sleep(0.25)
        print("  no answer to:", hook)

    async def shot(self, name, wait):
        await asyncio.sleep(wait)
        if not await self.in_front():
            print("  no picture: Vastra is not in front")
            return
        png = await self.shots.get_screenshot()
        if not await self.in_front():
            print("  picture thrown away: Vastra left the front meanwhile")
            return
        with open(os.path.join(self.out, name + ".png"), "wb") as f:
            f.write(png)
        print("  picture", name, len(png), "bytes")

    async def run(self, steps):
        for line in steps:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            print(">", line)
            what, _, rest = line.partition(" ")
            if what == "launch":
                self.mark = len(await self.log())
                await self.files.set_file_contents(MARK, b"on")
                await self.start(BID, kill_existing=True)
                if not await self.wait(20, " phase active"):
                    print("STOPPED: Vastra did not come to the front")
                    return False
            elif what in ("front", "away"):
                self.mark = len(await self.log())
                await self.start(BID if what == "front" else ELSEWHERE, kill_existing=False)
            elif what == "cmd":
                await self.cmd(rest)
            elif what == "waitfor":
                seconds, _, want = rest.partition(" ")
                if not await self.wait(float(seconds), want):
                    print("STOPPED: never logged:", want)
                    return False
            elif what == "shot":
                name, _, wait = rest.partition(" ")
                await self.shot(name, float(wait or 1.2))
            elif what == "sleep":
                await asyncio.sleep(float(rest))
            else:
                print("STOPPED: unknown step")
                return False
        return True


async def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    async with UserspaceRsdTunnel() as rsd:
        async with DvtProvider(rsd) as dvt, ProcessControl(dvt) as pc, Screenshot(dvt) as shots:
            if sys.argv[1] == "probe":
                print("connected:", rsd.product_type, rsd.product_version, "| Vastra's process:",
                      await pc.process_identifier_for_bundle_identifier(BID))
                return True
            out = sys.argv[2] if len(sys.argv) > 2 else "shots"
            os.makedirs(out, exist_ok=True)
            with open(sys.argv[1], encoding="utf-8") as f:
                steps = f.read().splitlines()
            usb = await create_using_usbmux()
            files = await HouseArrestService.create(usb, BID)
            phone = Phone(pc, shots, files, out)
            try:
                ok = await phone.run(steps)
            finally:
                lines = await phone.log()
                with open(os.path.join(out, "vs-diag.log"), "w", encoding="utf-8") as f:
                    f.write("\n".join(lines) + "\n")
                pid = await pc.process_identifier_for_bundle_identifier(BID)
                if pid:
                    await pc.kill(pid)
                for p in (MARK, CMD, CMD + ".new", LOG):
                    await files.rm_single(p, force=True)
                print("log:", len(lines), "lines; hooks off")
                await files.close()
            return ok


if __name__ == "__main__":
    sys.exit(0 if asyncio.run(main()) else 1)
