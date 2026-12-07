# OpenBMC Docker Build Environment

This project provides a Docker-based build environment for OpenBMC/Yocto-based firmware development, including cache and mirror support for downloads and sstate artifacts. It is designed to make building OpenBMC in a reproducible, isolated Linux container easier while keeping your local build directories and caches mapped into the container.

This repository focuses on the build tooling and container workflow rather than the full SDK source tree itself. The actual OpenBMC source is located under `SDK_v11.04/`.

## Features

- Ubuntu 24.04-based build container
- Preinstalled Yocto/OpenBMC build dependencies
- User/UID/GID mapping so files created inside the container remain owned by the host user
- Docker volume mounting for:
  - `DL_DIR` downloads cache
  - `SSTATE_DIR` shared state cache
  - `TMPDIR` release/tmp workspace
  - the OpenBMC source tree
- Mirror synchronization helper for reusing downloaded artifacts and sstate caches
- Simple scripts for building and entering the container

## Repository Layout

```text
.
├── Dockerfile                  # Container image definition
├── build-container             # Builds the Docker image
├── entrycontainer_SDK_v11.04   # Starts the OpenBMC build container
├── gitconfig                   # Git config copied into the container user home
├── mirror.ini                 # Build cache and mirror configuration
├── sync_mirror.sh              # Copies DL_DIR and SSTATE_DIR to mirror paths
├── SDK_v11.04/                 # OpenBMC SDK / source tree
├── download_SDK_v11.04        # Utility for downloading the SDK
├── LICENSE
└── README.md
```

## Requirements

- Linux host
- Docker Engine installed and running
- Git
- Basic shell access
- Sufficient disk space for the OpenBMC source tree, downloads cache, and sstate cache

## Build the Container Image

The image is built using the `Dockerfile` in the project root.

Run:

```bash
./build-container
```

This script performs the following:

- copies the host `~/.gitconfig` to the repo root as `gitconfig`
- builds the image tagged as `obmcbuilder:latest`

Equivalent manual form:

```bash
docker build \
  --build-arg userid=$(id -u) \
  --build-arg groupid=$(id -g) \
  --build-arg username=$(id -un) \
  --tag obmcbuilder:latest .
```

## Configure the Build Environment

Edit `mirror.ini` with the actual paths on your host machine.

Example:

```ini
DL_DIR=/home/your-user/openbmc/downloads
SSTATE_DIR=/home/your-user/openbmc/sstate-cache
TMPDIR=/home/your-user/openbmc/release/tmp

MIRROR_DOWNLOADS=/mirror/openbmc/downloads
MIRROR_SSTATE=/mirror/openbmc/sstate-cache

BB_GENERATE_MIRROR_TARBALLS="1"
BB_GIT_SHALLOW="1"
BB_GIT_SHALLOW_DEPTH="1"
BB_GENERATE_SHALLOW_TARBALLS="1"
BB_FETCH_PREMIRRORONLY="0"
BB_NO_NETWORK="0"
```

These values are used by the container to point Yocto/OpenBMC build tools to the right download cache, sstate cache, and temporary build area.

## Start the Build Container

Start the build shell with:

```bash
./entrycontainer_SDK_v11.04
```

This script:

- reads `mirror.ini`
- validates required variables
- mounts the source tree and cached directories into the container
- exports Yocto build environment variables
- launches the container with the OpenBMC source mounted under `~/openbmc`

Inside the container, you can run the OpenBMC build commands from the project directory.

## Dockerfile Overview

The container is based on Ubuntu 24.04 and includes the packages needed for OpenBMC/Yocto builds, including:

- build tools (`make`, `gcc`, `cmake`, `ninja`)
- version control (`git`, `git-lfs`, `subversion`)
- compression and archive tools (`xz`, `lz4`, `zstd`, `unzip`)
- Python utilities for Yocto tasks
- `qemu-system-arm` and other relevant runtime tools
- `tmux`, `screen`, `vim`, `less`, `nano` for a usable development shell

The image also creates a host-matching user account so that generated files stay owned by the correct user.

## Mirror and Cache Synchronization

The script `sync_mirror.sh` can copy the build caches to a mirror location for reuse across runs.

Example:

```bash
./sync_mirror.sh
```

or:

```bash
./sync_mirror.sh /path/to/mirror.ini
```

This script reads the configured `DL_DIR` and `SSTATE_DIR` and syncs them to the target mirror directories using `rsync`.

## Typical Workflow

1. Build the Docker image:

   ```bash
   ./build-container
   ```

2. Update `mirror.ini` with your host directories.

3. Launch the build container:

   ```bash
   ./entrycontainer_SDK_v11.04
   ```

4. Work inside the container at `~/openbmc`.

5. Build your OpenBMC image using the normal Yocto/OpenBMC build flow.

6. Optionally synchronize caches for future reuse:

   ```bash
   ./sync_mirror.sh
   ```

## Notes

- The project is intended to provide a portable and repeatable OpenBMC build environment.
- The actual SDK and firmware source code is stored under `SDK_v11.04/`.
- The root folder is mainly the Docker automation layer around that source tree.
- Ensure the host directories referenced in `mirror.ini` already exist and have enough free disk space.

## License

This project is distributed under the licensing terms included in the repository. See `LICENSE` for details.

my CPU is

Architecture:                         x86_64
CPU op-mode(s):                       32-bit, 64-bit
Byte Order:                           Little Endian
Address sizes:                        39 bits physical, 48 bits virtual
CPU(s):                               16
On-line CPU(s) list:                  0-15
Thread(s) per core:                   1
Core(s) per socket:                   12
Socket(s):                            1
NUMA node(s):                         1
Vendor ID:                            GenuineIntel
CPU family:                           6
Model:                                186
Model name:                           13th Gen Intel(R) Core(TM) i7-1360P
Stepping:                             2
CPU MHz:                              3684.475
CPU max MHz:                          5000.0000
CPU min MHz:                          400.0000
BogoMIPS:                             5222.40
Virtualization:                       VT-x
L1d cache:                            288 KiB
L1i cache:                            192 KiB
L2 cache:                             7.5 MiB
NUMA node0 CPU(s):                    0-15
Vulnerability Gather data sampling:   Not affected
Vulnerability Itlb multihit:          Not affected
Vulnerability L1tf:                   Not affected
Vulnerability Mds:                    Not affected
Vulnerability Meltdown:               Not affected
Vulnerability Mmio stale data:        Not affected
Vulnerability Reg file data sampling: Mitigation; Clear Register File
Vulnerability Retbleed:               Not affected
Vulnerability Spec rstack overflow:   Not affected
Vulnerability Spec store bypass:      Mitigation; Speculative Store Bypass disab
                                      led via prctl and seccomp
Vulnerability Spectre v1:             Mitigation; usercopy/swapgs barriers and _
                                      _user pointer sanitization
Vulnerability Spectre v2:             Mitigation; Enhanced / Automatic IBRS; IBP
                                      B conditional; RSB filling; PBRSB-eIBRS SW
                                       sequence; BHI BHI_DIS_S
Vulnerability Srbds:                  Not affected
Vulnerability Tsx async abort:        Not affected
Flags:                                fpu vme de pse tsc msr pae mce cx8 apic se
                                      p mtrr pge mca cmov pat pse36 clflush dts 
                                      acpi mmx fxsr sse sse2 ss ht tm pbe syscal
                                      l nx pdpe1gb rdtscp lm constant_tsc art ar
                                      ch_perfmon pebs bts rep_good nopl xtopolog
                                      y nonstop_tsc cpuid aperfmperf tsc_known_f
                                      req pni pclmulqdq dtes64 monitor ds_cpl vm
                                      x smx est tm2 ssse3 sdbg fma cx16 xtpr pdc
                                      m sse4_1 sse4_2 x2apic movbe popcnt tsc_de
                                      adline_timer aes xsave avx f16c rdrand lah
                                      f_lm abm 3dnowprefetch cpuid_fault epb ssb
                                      d ibrs ibpb stibp ibrs_enhanced tpr_shadow
                                       vnmi flexpriority ept vpid ept_ad fsgsbas
                                      e tsc_adjust bmi1 avx2 smep bmi2 erms invp
                                      cid rdseed adx smap clflushopt clwb intel_
                                      pt sha_ni xsaveopt xsavec xgetbv1 xsaves s
                                      plit_lock_detect avx_vnni dtherm ida arat 
                                      pln pts hwp hwp_notify hwp_act_window hwp_
                                      epp hwp_pkg_req umip pku ospke waitpkg gfn
                                      i vaes vpclmulqdq rdpid movdiri movdir64b 
                                      fsrm md_clear serialize arch_lbr flush_l1d
                                       arch_capabilities

my DIMM is DDR4 64GB

my Disk all is NVME
