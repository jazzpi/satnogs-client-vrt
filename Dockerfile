FROM librespace/satnogs-client:2.2-695 AS base

FROM base AS builder

RUN apt-get update \
	&& apt-get install -qy --no-install-recommends build-essential cmake libsoapysdr-dev libzmq3-dev \
	&& rm -r /var/lib/apt/lists/*

ARG VRT_IQ_TOOLS_REPO=https://github.com/jazzpi/vrt-iq-tools.git
ARG VRT_IQ_TOOLS_REF=c4c85b1fa7d4b0c050a81344c718f98c4ad4de7c

# A full clone, not a tarball: the CMake configure step fetches the libvrt
# submodule itself and refuses to run outside a git checkout.
RUN git clone "${VRT_IQ_TOOLS_REPO}" /usr/local/src/vrt-iq-tools \
	&& git -C /usr/local/src/vrt-iq-tools checkout "${VRT_IQ_TOOLS_REF}"

RUN cmake -S /usr/local/src/vrt-iq-tools -B /usr/local/src/vrt-iq-tools/build \
	&& cmake --build /usr/local/src/vrt-iq-tools/build -j"$(nproc)" \
		--target vrt_forwarder VrtDevice

FROM base

LABEL org.opencontainers.image.description="satnogs-client that observes a sub-band of a shared VRT IQ stream (vrt-iq-tools)"

COPY --from=builder /usr/local/src/vrt-iq-tools/build/vrt_forwarder /usr/local/bin/
COPY --from=builder /usr/local/src/vrt-iq-tools/build/libVrtDevice.so /usr/local/lib/SoapySDR/modules0.8/
COPY flowgraph_dispatcher /usr/local/bin/flowgraph_dispatcher
