# Building the direct Meta PC VR ride menu

This is the Windows x64 emulator source for the direct Meta ride menu derived from the SteamVR beta 2 source. The reference game executable has SHA-256 `EE895853EEF5A161C4FF4E5C1DCA37A1A4EF25A0B5E6B7377F443BED95DC7A8E`.

1. Extract this source archive into a new folder on a local Windows drive.
2. Install MSYS2 with the MINGW64 toolchain and GNU Make, and install Python 3 for Windows. The reference build used MinGW-w64 GCC 16.2.0-4, binutils 2.47-3, SDL2 2.32.10-1, SDL2_net 2.4.0-1, zlib 1.3.2-2 and OpenXR SDK 1.1.62-1. See [MSYS2 setup](https://www.msys2.org/) and the [package archive](https://repo.msys2.org/mingw/mingw64/).
3. From the extracted folder, run `py -3 Build-Windows.py --msys2 C:\msys64`. The script verifies the source inputs, builds the emulator and copies its four matching runtime libraries to `bin64`. A multicore build uses four jobs by default.
4. To run your build, use the matching Windows player package and place the generated files in its bin/MetaMenu folder, keeping a copy of the original package. Supply your own compatible Revision B ROM set as described in the player instructions.

`Profile/ppc.gcda` contains the GCC training counters for the PowerPC emulator. GCC uses these counters to optimize the code and rejects incompatible profile data. Musashi's source generator and all 93 linked objects are built from source. No headset or game data is needed to compile.

The build uses the original link timestamp so the Windows header and checksum can be reproduced. The script verifies the complete executable against the player release. Software notices are included under `Docs/`.
