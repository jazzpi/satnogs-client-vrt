# satnogs-client-vrt

A [satnogs-client](https://gitlab.com/librespacefoundation/satnogs/satnogs-client) Docker image that
observes a sub-band of a shared [VRT](https://github.com/tftelkamp/vrt-iq-tools) IQ stream instead of
owning an SDR. One SDR, run by `rtlsdr_to_vrt` (or any other `*_to_vrt` source), can then feed a
SatNOGS station and other VRT clients, such as `vrt_rffft`, at the same time.

## How it works

The image is the upstream `librespace/satnogs-client` image plus:

- **`vrt_soapy`** (`libVrtDevice.so`), a SoapySDR module that exposes a VRT stream as the Soapy
  device `driver=vrt_device`.
- **`vrt_forwarder`**, to republish a VRT stream from another host or container on `localhost`, where
  `vrt_soapy` looks for it.
- **A `flowgraph_dispatcher` wrapper** in `/usr/local/bin`, ahead of the real one in `/usr/bin`.

The SatNOGS flowgraphs tune the SDR to `rx-freq − lo-offset` and then shift digitally by
`lo-offset`. A VRT stream can't be retuned; its centre frequency belongs to whoever runs the source.
So for `driver=vrt_device`, the wrapper looks up the stream's centre frequency and sample rate, then
sets:

- `--lo-offset` = `rx-freq − stream centre`
- `--samp-rate-rx` = the stream's sample rate

The satellite sits exactly `lo-offset` away from the stream centre, so shifting by `lo-offset`
moves it to 0 Hz; the ignored tune request isn't needed. Any other Soapy device is passed through
unchanged.

Only satellites inside the stream's bandwidth can be observed. An observation outside it fails at
the start, with a message saying so.

## Usage

On the host, run the VRT source and any other clients, for example:

```sh
rtlsdr_to_vrt --freq 436e6 --rate 2.048e6 --gain 28
vrt_rffft --path ./rffft
```

In the satnogs-client environment:

```sh
SATNOGS_SOAPY_RX_DEVICE=driver=vrt_device,vrt_instance=0
```

`SATNOGS_RX_SAMP_RATE` is overridden with the stream's rate. `SATNOGS_LO_OFFSET` is replaced. RF
gain is set on the VRT source; the client's gain settings have no effect.

A Docker Compose sketch, with the client on a bridge network and `vrt_forwarder` as a sidecar sharing
its network namespace:

```yaml
services:
  satnogs_client:
    image: ghcr.io/jazzpi/satnogs-client-vrt:latest
    # ... as for the upstream image

  vrt_forwarder:
    image: ghcr.io/jazzpi/satnogs-client-vrt:latest
    network_mode: 'service:satnogs_client'
    # the bridge gateway, i.e. the host running the VRT source
    command: 'vrt_forwarder --address 172.30.0.1 --port 50100 --pub-port 50100'
    read_only: true
    restart: 'unless-stopped'
```

## Known issues

- **Flowgraphs are killed at the end of every observation.** `vrt_soapy` doesn't close its ZeroMQ
  socket in `closeStream`, so tearing down the device hangs in `zmq_ctx_destroy`. The dispatcher
  sends SIGKILL two seconds later, after the flowgraph has already stopped.
- **Samples aren't scaled to ±1.** The flowgraph gets the raw 16-bit values. Demodulation doesn't
  care, but waterfall levels are about 90 dB higher than usual. Keep
  `SATNOGS_WATERFALL_AUTORANGE` on (the default).
- **"Gain out of range" errors** are logged at flowgraph start, because `vrt_soapy` has no gain
  controls. They are harmless.

## Building

```sh
docker build -t satnogs-client-vrt .
```

The `FROM` line pins the upstream satnogs-client image, and `VRT_IQ_TOOLS_REF` pins the vrt-iq-tools
commit. GitHub Actions builds `linux/amd64` and `linux/arm64` images and pushes them to
`ghcr.io/jazzpi/satnogs-client-vrt`.

## Licences

The image redistributes satnogs-client (AGPL-3.0) and the SatNOGS flowgraphs and GNU Radio modules
that come with the upstream image; see their upstream repositories for source.
[vrt-iq-tools](https://github.com/tftelkamp/vrt-iq-tools) is MIT licensed.
