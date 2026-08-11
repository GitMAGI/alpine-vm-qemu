# Alpine Linux aarch64 on QEMU in Termux

Run an **Alpine Linux ARM64** VM with **Docker** inside Termux, on an **ARM64**
Android device. No cross-architecture emulation: host and guest share the same
architecture, for the best performance achievable without hardware acceleration.

---

## How it works (and what to expect)

On Android, apps **do not have access to KVM**, so the VM runs under software
emulation (**TCG**). Native performance is not achievable.

Staying on **aarch64** (the same architecture as the host) brings two concrete
advantages over emulating an x86 VM:

- TCG translates instructions of the same family more efficiently → smoother execution;
- Docker pulls and runs **native `linux/arm64` images**, with no second layer of
  emulation inside the containers.

Result: **ARM64 host → ARM64 guest → ARM64 containers**, all consistent.

---

## Requirements

- **Termux** and **Termux:API** installed from the same source (F-Droid recommended).
- At least **4 GB of RAM** on the device (the VM uses 2).
- About **12 GB free** (10 GB virtual disk + ISO).
- Internet connection for the first download.

---

## Project structure

| File                | Role                                                         |
| ------------------- | ------------------------------------------------------------ |
| `install_alpine.sh` | Installs QEMU/Docker, downloads Alpine, creates the disk and starts the install. |
| `start_alpine.sh`   | Boots the already-installed VM (boots from disk).            |
| `answers.txt`       | Automatic answers for `setup-alpine`.                        |
| `docker_conf.sh`    | Configures Docker inside the VM.                             |

---

## Installation

### 1. Clone the repository

```bash
git clone https://github.com/GitMAGI/alpine-vm-qemu.git && cd alpine-vm-qemu
```

### 2. Start the installation

```bash
bash install_alpine.sh
```

The script installs the packages, downloads the ISO, creates the disk and boots the VM.

### 3. Install Alpine inside the VM

When the `login:` prompt appears, log in as **root**:

```
root
```

Then **paste** the command the script has already placed on the clipboard (if
something else ended up on the clipboard, type it by hand):

```bash
mkdir -p /mnt/vm-shared && mount -t 9p -o trans=virtio vm-shared /mnt/vm-shared && setup-alpine -f /mnt/vm-shared/answers.txt
```

During setup you will be asked to **set the root password**: write it down, you
will need it for SSH. When done, power off the VM:

```bash
poweroff
```

---

## Booting the VM

Open a **new Termux session** and run:

```bash
cd alpine-vm-qemu
bash start_alpine.sh
```

Log in as **root** with the password you chose earlier. On the **first boot**,
paste the command (already on the clipboard) to configure Docker:

```bash
chmod +x /vm-shared/docker_conf.sh && ./../vm-shared/docker_conf.sh
```

---

## Connecting via SSH

From **another Termux session** (not from inside the VM):

```bash
ssh root@localhost -p 2222
```

If SSH reports a host key conflict (**host key mismatch**), remove the old entry
and try again:

```bash
ssh-keygen -R "[localhost]:2222"
```

---

## Shared folder

A shared space links Termux and the VM:

- on the **Termux** side: `~/vm-shared`
- on the **VM** side: `/vm-shared`

Copy files here to move them between host and guest.

---

## Using Docker from Termux

The script adds `DOCKER_HOST=tcp://localhost:2375` to your `~/.profile`. After
reopening the shell you can run containers directly from Termux, without entering
the VM:

```bash
docker run hello-world
```

> Tip: prefer images with an **arm64** manifest (almost all have one today). An
> x86-only image would trigger emulation and defeat the optimization.

---

## Performance and tuning

Performance depends on the SoC. You can adjust these parameters at the top of
both scripts:

- **`SMP`** — number of vCPUs. Set it equal to the phone's **physical cores**;
  under TCG, going higher does not help and often makes things worse. (Defaults
  to `nproc`.)
- **`RAM`** — with `highmem=off` it is best to stay **≤ 3 GB**. Setting it too
  high can cause the *"Addressing limited to 32 bits"* error.
- **`tb-size`** and **`thread=multi`** — already enabled: they turn on
  multi-threaded TCG, the most useful tuning in the absence of KVM.

---

## Troubleshooting

- **The VM stays at the UEFI prompt / cannot find the boot entry**: make sure the
  NVRAM file `edk2-aarch64-vars.fd` exists in the project folder (it is created
  by `install_alpine.sh`). Do not delete it between boots.
- **"Addressing limited to 32 bits" error**: lower `RAM` (≤ 3 GB) and keep
  `highmem=off`.
- **`termux-clipboard-set: command not found`**: install the **Termux:API** app
  in addition to the package, or type the setup commands by hand.
- **Interrupted download / invalid checksum**: delete `alpine-*.iso` and re-run
  the script.

---

## License

MIT. See the `LICENSE` file.
