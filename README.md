# MediaDeviceDriversExtra (WD My Cloud EX4100)

A WD OS5 app that replaces **TV/Media Device Drivers** and adds Realtek RTL28xxU DVB-T USB sticks (e.g. `0bda:2838`).
Hauppauge sticks keep working: the app loads the same modules as the original, then the Realtek ones.

**Status: not yet built against WD's kernel source, and not tested on a NAS.** Built for firmware 5.33.103 and
TV/Media Device Drivers 0.6.9.

## How it's built

The original app's modules are not in this repository (they are Hauppauge's binaries). You copy them from your NAS.
The Realtek modules are built here, from the Linux media source that the original app records (`static/MediaDeviceDriversExtra/src`,
Linux commit `e30cc79cc80f`), against WD's own EX4100 kernel source. The build stops if:

- the kernel source doesn't match the NAS's kernel config or name,
- any module needs a symbol that nothing provides,
- a data structure shared with the original modules is laid out differently (`abi_check.py`),
- a module would load before one it depends on.

## Build (x86-64 Linux with Docker)

1. On the NAS, copy the original app (as root; adjust the volume):
   ```sh
   cd /mnt/HD/HD_a2/Nas_Prog
   tar czf /mnt/HD/HD_a2/Public/mdd.tar.gz MediaDeviceDrivers
   ```
2. Clone [WD-NAS-App-Builder](https://github.com/paul-norman/WD-NAS-App-Builder) and copy this repository's `apps` and
   `static` folders into it.
3. Put two files in `static/MediaDeviceDriversExtra/local/`: `mdd.tar.gz` (from step 1) and `gpl.tar.gz` (WD's GPL source for
   the EX4100, firmware 5.33.103, renamed).
4. From the clone's root:
   ```bash
   MODEL_OVERRIDE=WDMyCloudEX4100 ./build.sh MediaDeviceDriversExtra 2>&1 | tee build.log
   ```
   The package is `packages/MediaDeviceDriversExtra/1.0.0/MediaDeviceDriversExtra_1.0.0_WDMyCloudEX4100.bin`.

If the build stops with `ERROR`, don't work around it: a mismatched module can crash the NAS. Send the log instead.

## Install

Back up first. In the NAS dashboard:

1. **Disable TV/Media Device Drivers** (Apps), and stop any TV server using the sticks. Its stop script force-removes
   modules, so only disable it while nothing is using them.
2. Install the `.bin` manually (Apps), and make sure the new app is enabled.
3. Over SSH:
   ```sh
   sh /mnt/HD/HD_a2/Nas_Prog/MediaDeviceDriversExtra/mddextra_ctl.sh status
   dmesg | tail -30
   ls -l /dev/dvb/*
   ```

Don't enable both apps at once. Disable this app before disabling or re-enabling the original. The log is
`/tmp/debug_apkg`.

## Safeguards

- Modules only load if the kernel signature and firmware version match the NAS.
- If loading crashes the NAS, it isn't retried: delete `Nas_Prog/_MediaDeviceDriversExtra.loading` to try again.
- Modules in use are never force-removed.
- A firmware update means rebuilding.

## Tools

- `static/MediaDeviceDriversExtra/nas_check.sh`, `mdd_check.sh`: read-only reports to run on the NAS.

## Licence

The Linux driver source in `static/MediaDeviceDriversExtra/src` is GPL-2.0 (see `LICENSE`); the scripts are released under
the same licence.

These are drivers only. To watch or record TV you need a TV server such as Tvheadend.
