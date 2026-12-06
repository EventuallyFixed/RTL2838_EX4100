FROM debian:buster

ENV LANG=C.UTF-8

# Cross-compiles the NAS's (ARM) kernel modules on an x86-64 machine. Buster for gcc 8.3, which builds a 4.14 kernel
# cleanly. Buster is end of life, so its packages are only on the archive mirror
RUN printf 'deb http://archive.debian.org/debian buster main\ndeb http://archive.debian.org/debian buster-updates main\ndeb http://archive.debian.org/debian-security buster/updates main\n' > /etc/apt/sources.list && \
	rm -f /etc/apt/sources.list.d/*

RUN apt-get -o Acquire::Check-Valid-Until=false update && \
	DEBIAN_FRONTEND=noninteractive apt-get install -yy \
	bc \
	bison \
	build-essential \
	ca-certificates \
	crossbuild-essential-armel \
	flex \
	kmod \
	libssl-dev \
	lzop \
	python3 \
	u-boot-tools \
	wget \
	xz-utils

# Volume that will point to the whole repository
VOLUME /data

WORKDIR /data
