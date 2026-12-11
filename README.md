### All in one one click AMD GPU DWORDs for your system. Useful for "Driver Only" installations or stripped drivers.

`amd-dwords.bat` applies the same values as the XOS Toolkit's "AMD Radeon GPU Tweaks". Run it, allow the administrator prompt, pick an option and restart your PC:

- **Apply Safe**: driver telemetry, Radeon Chill and Radeon Boost off, PCIe ASPM and spread spectrum off. ULPS is left to the driver.
- **Apply Experimental**: Safe plus forced high clocks and clock/power gating off. The GPU runs hotter and uses more power at idle.
- **Revert**: every value back to the installed driver's own default, read from its INF.

If the driver's INF cannot be read (the script says so), Safe and Revert delete the values instead of restoring the driver's defaults.

All three options change every AMD GPU in the system, disable (or restore) the AMD crash and log services, and turn the global MPO switch off (or back to the Windows default).

Radeon-ID (a.k.a. Amernime custom drivers): https://sourceforge.net/projects/radeon-id-distribution/files/

If you want to strip the driver yourself, here is the @amitxvv's guide https://github.com/amitxv/PC-Tuning/blob/main/docs/configure-amd.md (currently taken down, leaving as placeholder)
