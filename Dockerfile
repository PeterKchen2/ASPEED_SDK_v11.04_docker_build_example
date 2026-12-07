# This image for OpenBMC build
# Use the official Ubuntu 24.04 LTS base image
FROM ubuntu:24.04

ARG TARGETPLATFORM
ARG DEBIAN_FRONTEND=noninteractive
ARG userid
ARG groupid
ARG username

ENV LANG=C.UTF-8
ENV LC_ALL=C.UTF-8
ENV OE_TERMINAL=tmux

# 安裝套件 (改用 apt 安裝 python3-websockets 避開 Ubuntu 24.04 pip 限制)
RUN apt-get update && apt-get install -yy \
    locales \
    build-essential chrpath cpio debianutils diffstat file gawk git git-lfs \
    iputils-ping libdata-dumper-simple-perl liblz4-tool libsdl1.2-dev libthread-queue-any-perl \
    python3 python3-pip python3-pexpect python3-git python3-jinja2 python3-websockets \
    rsync xz-utils unzip curl bc bzip2 lz4 ninja-build cmake \
    socat subversion texinfo wget zstd tmux screen vim less nano qemu-system-arm htop ca-certificates \
 && locale-gen en_US.UTF-8 \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8
ENV LANGUAGE=en_US:en

# 先移除 Ubuntu 24.04 預設的 ubuntu 帳號 (UID/GID 1000) 避免建立使用者時發生衝突
RUN userdel -r ubuntu 2>/dev/null || true \
 && groupdel ubuntu 2>/dev/null || true \
 && groupadd -g $groupid $username \
 && useradd -m -u $userid -g $groupid $username \
 && echo $username >/root/username

COPY gitconfig /home/$username/.gitconfig
RUN chown $userid:$groupid /home/$username/.gitconfig

ENV HOME=/home/$username
ENV USER=$username
ENV USERNAME=$username
ENV WORKFOLDER=/home/$username/openbmc

WORKDIR $HOME

ENTRYPOINT [ "bash", "-c", "chroot --userspec=${USERNAME}:${USERNAME} / /bin/bash -c 'cd ${WORKFOLDER} && exec /bin/bash -i'" ]

