<!-- SPDX-License-Identifier: CC-BY-4.0 -->

<table style="border-collapse: collapse; border: none;">
  <tr style="border-collapse: collapse; border: none;">
    <td style="border-collapse: collapse; border: none;">
      <a href="http://www.openairinterface.org/">
         <img src="./images/oai_final_logo.png" alt="" border=3 height=50 width=150>
         </img>
      </a>
    </td>
    <td style="border-collapse: collapse; border: none; vertical-align: center;">
      <b><font size = "5">Deploy Libre SDR USRP clone: OpenAirInterface 5G SA with a commercial phone using Docker Compose</font></b>
    </td>
  </tr>
</table>

# Deploy Libre SDR USRP Clone

This tutorial builds a **complete over-the-air 5G standalone (SA) network for less than 600 EUR of hardware** (without the PC, antennas and shipping, see [section 1](#1-hardware-and-cost)): the OAI 5G core and the OAI gNB run in Docker containers on one PC, a LibreSDR B220 mini (a low-cost USRP B210 clone) is the radio, and an unmodified commercial 5G phone with a programmable SIM card is the UE. It covers:

- **Radio bring-up**: the FPGA image that the clone needs, and its use from the `oai-gnb` container.
- **SIM card and phone preparation**: PLMN 999/70, subscriber keys, APN and 5G SA mode.
- **Registration and PDU session of a commercial UE**, with the logs of every network function and a packet capture (3GPP TS 23.502 clauses 4.2.2.2 and 4.3.2.2.1).

All OAI images are the official `develop` images from Docker Hub. Nothing is built.

![LibreSDR topology](./images/LIBRESDR.png)

<a href="./images/LIBRESDR_SETUP.jpg"><img src="./images/LIBRESDR_SETUP.jpg" alt="Lab setup: mini PC, LibreSDR with antennas, Moto G67 5G, SIM card and USB SIM card reader" width="900"></a>

From left to right: the PC that runs the core and the gNB, the LibreSDR with its antennas and the Moto G67 5G connected to the network `OpenAirInterface`. In front: a sysmoISIM-SJA5 card and the USB SIM card reader. The labels on the PC and the LibreSDR were added to the photo.

> **Radio licence**: band n78 is licensed spectrum in most countries. Use a shielded box or cables with attenuators, or get a test licence from your regulator before you transmit over the air.

## At A Glance

| Item | Value |
| ---- | ----- |
| Goal | Connect a commercial 5G phone to OAI CN5G and OAI gNB through a LibreSDR, and validate user-plane traffic |
| PLMN / TAC | 999/70 / 1 |
| Radio | LibreSDR B220 mini on USB 3, UHD device type `b200` |
| Cell | Band n78 (TDD), 20 MHz (51 PRB), 30 kHz SCS, SISO, centre 3489.60 MHz, SSB 3491.04 MHz (NR-ARFCN 632736), PCI 0 |
| UE | Motorola Moto G67 5G, Android 16, with a sysmoISIM-SJA5 card |
| UE subscription | `imsi-999700000190126`, DNN `internet`, S-NSSAI SST 1 |
| UE address pool | `12.1.1.128/25` (DNN `internet`) |
| Working directory | `oai-cn5g-fed/docker-compose` |
| Compose file | `docker-compose-basic-nrf-libresdr.yaml` |
| Core configuration | `conf/libresdr/cn_config.yaml` |
| gNB configuration | `ran-conf/gnb.sa.band78.51prb.libresdr.conf` |
| Subscriber helper | `provision_subscriber.sh` |
| Result folder used below | `/tmp/oai/libresdr` |

**Reading time**: ~20 minutes

**Replication time**: ~1 hour with a programmed SIM card.

**Compute resource recommendation**: a PC with a USB 3 port, 8 CPU threads and 8 GB RAM. The recorded run used an AMD Ryzen AI 9 HX 470 with 27 GB RAM.

**TABLE OF CONTENTS**

1. [Hardware And Cost](#1-hardware-and-cost)
2. [Pre-Requisites](#2-pre-requisites)
3. [Prepare The LibreSDR](#3-prepare-the-libresdr)
4. [Prepare The SIM Card And The Phone](#4-prepare-the-sim-card-and-the-phone)
5. [Deploy The Core And The gNB](#5-deploy-the-core-and-the-gnb)
6. [Run And Verify](#6-run-and-verify)
7. [Logs And Test Capture](#7-logs-and-test-capture)
8. [Cleanup](#8-cleanup)

## 1. Hardware And Cost

| Item | Used in this tutorial | Price (approx.) |
| ---- | --------------------- | --------------- |
| SDR | [LibreSDR B220 mini](https://www.aliexpress.com/item/1005008177145326.html) (USRP B210 clone), version XC7A200T + AD9361. EU shop: [SDRstore.eu](https://www.sdrstore.eu/software-defined-radio/instruments/usrp/libresdr-b210-mini-b220-mini-2r2t-xc7a200tad9361-or-xc7a100tad9363-sdr-uhd-pluto-oai-compatible/) | 345 EUR |
| Phone | [Motorola Moto G67 5G](https://geizhals.de/motorola-moto-g67-256gb-pantone-arctic-seal-a3711382.html) | 140 EUR |
| SIM card | [sysmocom sysmoISIM-SJA5-S17](https://shop.sysmocom.de/sysmoISIM-SJA5-S17-SIM-USIM-ISIM-Card-10-pack-with-ADM-keys-S17-chip-for-SUCI-in-USIM/sysmoISIM-SJA5-S17-10p-adm) (programmable UICC, with ADM keys) | 8 EUR per card |
| SIM programmer | [USB SIM card reader/writer](https://www.aliexpress.com/item/32859517441.html) | 5 EUR |
| **Total** | | **498 EUR** |

The PC used in this tutorial is a [GEEKOM A9 Max](https://www.geekom.de/geekom-a9-max-mini-pc/) mini PC with an AMD Ryzen AI 9 HX 470 and Ubuntu 26.04. It is not included in the total.

**SDR details**

| Item | Value |
| ---- | ----- |
| FPGA | Xilinx Artix-7 XC7A200T |
| RF transceiver | Analog Devices AD9361, 50 MHz to 6 GHz |
| USB controller | Cypress FX3, USB 3 |
| Transmit amplifier | ADL5544, about +17 dB, not present on a USRP B210 |
| USB ID and UHD name | `2500:0020`, detected by UHD as `B210` |

**Phone details**

| Item | Value |
| ---- | ----- |
| Model | Moto G67 5G |
| Chipset / modem | MediaTek MT6835 |
| Android | 16, security patch of October 2026 |
| Radio capability used | 5G SA, band n78 |

## 2. Pre-Requisites

Complete the [deployment pre-requisites](./DEPLOY_PRE_REQUISITES.md) before starting. This lab also needs `adb` (Android platform tools) with USB debugging enabled on the phone, `nc` (netcat), and [pySim](https://github.com/osmocom/pysim) if you program the SIM card yourself. UHD is not needed on the host: the `oai-gnb` image contains it. The commands below use `docker-compose`; replace it with `docker compose` if your host only has Compose v2.

**Enable USB debugging on the phone**: tap *Settings > About phone > Device identifiers > Build number* seven times to unlock the developer options, turn on *USB debugging* in *Settings > System > Developer options*, connect the USB cable and accept the prompt on the phone. `adb devices` must list the phone as `device`. The menu names can differ on other phones.

All commands below run from the `docker-compose` folder. Pull the images and create the result folder:

``` shell
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-libresdr.yaml pull
docker-compose-host $: rm -rf /tmp/oai/libresdr && mkdir -p /tmp/oai/libresdr && chmod 777 /tmp/oai/libresdr
```

The gNB is a real-time process. Set the CPU to its performance mode (until the next reboot) and avoid heavy jobs on the same PC:

``` shell
docker-compose-host $: echo performance | sudo tee /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor
```

The versions of the recorded run:

| Image | Created |
| ----- | ------- |
| `oaisoftwarealliance/oai-amf:develop` | 2026-12-25 |
| `oaisoftwarealliance/oai-ausf:develop` | 2026-11-20 |
| `oaisoftwarealliance/oai-gnb:develop` | 2026-12-26 |
| `oaisoftwarealliance/oai-nrf:develop` | 2026-12-16 |
| `oaisoftwarealliance/oai-smf:develop` | 2026-12-25 |
| `oaisoftwarealliance/oai-udm:develop` | 2026-12-23 |
| `oaisoftwarealliance/oai-udr:develop` | 2026-11-20 |
| `oaisoftwarealliance/oai-upf:develop` | 2026-12-24 |
| `oaisoftwarealliance/trf-gen-cn5g:latest` | 2025-08-21 |

## 3. Prepare The LibreSDR

The FPGA of this board (XC7A200T) differs from the one of a USRP B210, so the FPGA image of Ettus does not work: UHD stops with `fx3 is in state 5`. The [LibreSDR-B220 project](https://github.com/poisson-fish/LibreSDR-B220) provides a compatible image. UHD loads it into the volatile memory of the FPGA at each start: nothing is written permanently to the board.

**Step 1: get the FX3 firmware**, with the downloader of the `oai-gnb` image, and the FPGA image, pinned to the tested commit:

``` shell
docker-compose-host $: mkdir -p libresdr-uhd-images
docker-compose-host $: docker run --rm --entrypoint python3 -v "$PWD/libresdr-uhd-images:/uhd" oaisoftwarealliance/oai-gnb:develop /opt/oai-gnb/bin/uhd_images_downloader.py -t b2xx_common_fw -i /uhd
docker-compose-host $: curl -L -o /tmp/oai/libresdr/usrp_b210_fpga.bin https://raw.githubusercontent.com/poisson-fish/LibreSDR-B220/b94bf23e23076377d9cd5490921c9b7eb24fe725/usrp_b210_fpga.bin
docker-compose-host $: echo "1041fca5d13fb3556d4db35820b47e3f3346bb19861807abea84474019ceb1f1  /tmp/oai/libresdr/usrp_b210_fpga.bin" | sha256sum -c
docker-compose-host $: sudo cp /tmp/oai/libresdr/usrp_b210_fpga.bin libresdr-uhd-images/
```

**Step 2: check that the board is detected.** Connect it to a USB 3 port:

``` shell
docker-compose-host $: docker run --rm --privileged -v /dev/bus/usb:/dev/bus/usb -v "$PWD/libresdr-uhd-images:/uhd:ro" -e UHD_IMAGES_DIR=/uhd --entrypoint uhd_find_devices oaisoftwarealliance/oai-gnb:develop
```

<!-- excerpt:find -->
```console
[INFO] [UHD] linux; GNU C++ version 13.3.0; Boost_108300; UHD_4.11.0.HEAD-0-g0d7ed3b1
--------------------------------------------------
-- UHD Device 0
--------------------------------------------------
Device Address:
    serial: <serial>
    name: LibreSDR_B220mini
    product: B210
    type: b200
```
<!-- /excerpt -->

**Radio settings.** The gNB configuration is adapted to this board:

| Parameter | Value | Reason |
| --------- | ----- | ------ |
| `att_tx` | 30 | About 60 dB of transmit gain; the board adds about 17 dB. Lower values transmit more power: change it in steps of 5 |
| `att_rx` | 22 | 46.75 dB of receive gain. With the phone close to the antenna, `att_rx` 14 gave a slower downlink in this lab, and 47 made the uplink fall back to MCS 0 |
| `pusch_TargetSNRx10` | 350 | The phone transmits with enough power for a high uplink MCS |
| `ul_bler_target_upper` / `ul_bler_target_lower` | .35 / .15 | Allows the uplink MCS to rise although about 10% of the first transmissions are repeated |

These values were tuned with the phone at a short distance (SS-RSRP about -78 dBm). Tune them again for another distance or antenna.

## 4. Prepare The SIM Card And The Phone

### 4.1 SIM Card

The card needs the PLMN 999/70 and a known Ki and OPc. The IMSI, Ki, OPc and the administrator key (ADM1) of each card are delivered by the vendor. If the card is already programmed for 999/70, go to section 4.2. Otherwise insert it into the reader and program it with pySim:

``` shell
docker-compose-host $: ./pySim-prog.py -p 0 -t sysmoISIM-SJA5 -a <ADM1> -x 999 -y 70 -i <IMSI> -s <ICCID> -k <KI> -o <OPC>
docker-compose-host $: ./pySim-read.py -p 0
```

`-p 0` selects the first PC/SC reader. Many low-cost USB readers are serial devices instead: if `/dev/ttyUSB0` appears when you connect the reader, replace `-p 0` with `-d /dev/ttyUSB0 -b 9600`.

> Three wrong ADM1 attempts can lock the card permanently. Keep the keys private: they are the only secret between the phone and the network, and must not appear in a repository, a log or a capture that you publish.

The recorded run used a card already programmed for 999/70, with the SUCI null protection scheme. The pySim commands above are not part of that run.

### 4.2 Phone

1. Insert the SIM card and turn on mobile data.
2. In the access point names (APN) of this SIM, create or select the APN `internet`, type `default`. The core also accepts the APN `oai`.

   ![APN page of the phone, with the APN internet selected](./images/LIBRESDR_PHONE_APN.png)

3. Set the preferred network type to 5G.
4. Turn off Wi-Fi for the tests, so that the traffic uses the 5G connection.

**Hidden settings.** These settings were changed on the phone of the recorded run. They are not, or not completely, visible in the normal menus:

| Setting | Value | Reason | Command |
| ------- | ----- | ------ | ------- |
| Allowed 5G modes of the operator (`carrier_nr_availabilities_int_array`) | `[1]` to `[1, 2]` | Allow SA in addition to NSA | Needs an application, see below |
| Operator name shown by the phone | `OpenAirInterface` | The AMF of this run does not send a network name | Optional, same application |
| Allowed network types | LTE and NR only | The phone does not search for 2G and 3G cells | `adb shell cmd phone set-allowed-network-types-for-users -s 0 11000001000000000000` |
| Mobile data always active (developer options) | On | Keeps the 5G session when Wi-Fi is on | `adb shell settings put global mobile_data_always_on 1` |

`-s 0` is the SIM slot. Check the network types with `adb shell cmd phone get-allowed-network-types-for-users -s 0`, which shows `LTE|LTE_CA|NR`. To allow all network types again, use the value `11001111101111111111`.

**5G SA mode.** Android can disable SA for operators that it does not know. Read the carrier configuration, where `1` is NSA and `2` is SA:

``` shell
docker-compose-host $: adb shell dumpsys carrier_config | grep carrier_nr_availabilities_int_array
```

If only `[1]` is listed, the phone never searches for the cell. The Moto G67 was in this case. Android accepts another value from an application signed with a certificate that the SIM card trusts (ARA-M rule, [UICC carrier privileges](https://source.android.com/docs/core/connect/uicc)):

1. Store the SHA-1 fingerprint of your signing certificate in the card, in `pySim-shell.py`, after `verify_adm`:

   ``` shell
   pySIM-shell (00:MF)> select ADF.ARA-M
   pySIM-shell (00:MF/ADF.ARA-M)> aram_store_ref_ar_do --aid FFFFFFFFFFFF --device-app-id <CERTIFICATE_SHA1> --android-permissions 0000000000000001 --apdu-always
   ```

2. Build an application with this service, sign it with the same certificate and install it with `adb install`:

   ``` java
   package lab.sa;
   import android.os.PersistableBundle;
   import android.service.carrier.*;
   /** Carrier config for the lab SIM: allow both NSA (1) and SA (2) 5G, and show the operator name OpenAirInterface. */
   public class Cfg extends CarrierService {
     @Override public PersistableBundle onLoadConfig(CarrierIdentifier id) {
       PersistableBundle b = new PersistableBundle();
       b.putIntArray("carrier_nr_availabilities_int_array", new int[]{1, 2});
       setName("OpenAirInterface"); // null restores the name sent by the network
       return b;
     }
     private void setName(String name) {
       try {
         int sub = android.telephony.SubscriptionManager.getDefaultDataSubscriptionId();
         boolean ok = getSystemService(android.telephony.TelephonyManager.class).createForSubscriptionId(sub).setOperatorBrandOverride(name);
         android.util.Log.i("LabSA", "operator name on sub " + sub + ": " + ok);
       } catch (RuntimeException e) { android.util.Log.e("LabSA", "operator name", e); }
     }
   }
   ```

   ``` xml
   <manifest xmlns:android="http://schemas.android.com/apk/res/android" package="lab.sa" android:versionCode="2" android:versionName="2">
     <uses-sdk android:minSdkVersion="29" android:targetSdkVersion="34"/>
     <application android:label="Lab 5G SA config" android:hasCode="true">
       <service android:name=".Cfg" android:exported="true" android:permission="android.permission.BIND_CARRIER_SERVICES">
         <intent-filter><action android:name="android.service.carrier.CarrierService"/></intent-filter>
       </service>
     </application>
   </manifest>
   ```

The command above then also lists `[1, 2]`. Other phones, for example those of the [list of tested COTS UEs](./LIST_OF_TESTED_COTSUE.md), can have a menu for this instead.

## 5. Deploy The Core And The gNB

All containers share one Docker network, `demo-oai-public-net` (bridge `demo-oai`, `192.168.70.128/26`). The gNB reaches the AMF and the UPF directly on it, without any route on the host:

| Container | Address | Container | Address |
| --------- | ------- | --------- | ------- |
| `oai-nrf` | 192.168.70.130 | `oai-ext-dn` | 192.168.70.135 |
| `mysql` | 192.168.70.131 | `oai-udr` | 192.168.70.136 |
| `oai-amf` | 192.168.70.132 | `oai-udm` | 192.168.70.137 |
| `oai-smf` | 192.168.70.133 | `oai-ausf` | 192.168.70.138 |
| `oai-upf` | 192.168.70.134 | `oai-gnb` | 192.168.70.140 |

**Step 1: put the phone in airplane mode, start the capture and deploy the core.** The first `docker-compose` command only creates the network, so that `tcpdump` (from the `oai-nrf` image) runs before the core starts:

``` shell
docker-compose-host $: adb shell cmd connectivity airplane-mode enable
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-libresdr.yaml up --no-start --scale oai-gnb=0
docker-compose-host $: docker run -d --rm --name oai-pcap --network host --cap-add NET_ADMIN --cap-add NET_RAW -v /tmp/oai/libresdr:/out --entrypoint tcpdump oaisoftwarealliance/oai-nrf:develop -U -n -i demo-oai -w /out/libresdr.pcap 'sctp or udp port 8805 or udp port 2152 or tcp port 8080 or tcp port 80 or icmp'
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-libresdr.yaml up -d --scale oai-gnb=0
```

**Step 2: add the SIM card to the subscriber database**, once `mysql` is healthy. The [helper](../docker-compose/provision_subscriber.sh) sends the keys to MySQL without writing them to a file. Start the lines with a space to keep them out of the shell history (`HISTCONTROL=ignorespace`):

``` shell
docker-compose-host $:  IMSI=<IMSI> KI=<KI> OPC=<OPC> ./provision_subscriber.sh
```

<!-- excerpt:provision -->
```console
imsi	method
999700000190126	5G_AKA
```
<!-- /excerpt -->

**Step 3: start the gNB** and check that all containers run:

``` shell
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-libresdr.yaml up -d oai-gnb
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-libresdr.yaml ps
```

<!-- excerpt:ps -->
```console
NAME         STATUS
mysql        Up 23 seconds (healthy)
oai-amf      Up 23 seconds (healthy)
oai-ausf     Up 23 seconds (healthy)
oai-ext-dn   Up 24 seconds (healthy)
oai-gnb      Up 12 seconds
oai-nrf      Up 24 seconds (healthy)
oai-smf      Up 23 seconds (healthy)
oai-udm      Up 23 seconds (healthy)
oai-udr      Up 22 seconds (healthy)
oai-upf      Up 23 seconds (healthy)
```
<!-- /excerpt -->

The gNB has found the radio and is connected to the AMF when its log shows:

``` shell
docker-compose-host $: docker logs oai-gnb 2>&1 | grep -E 'Detected Device|Operating over|RX Gain|NGSetup'
```

<!-- excerpt:gnb-start -->
```console
75562.370139 [NGAP]   A Send NGSetupRequest to AMF
75562.370567 [NGAP]   A Received NGSetupResponse from AMF
[INFO] [B200] Detected Device: B210
[INFO] [B200] Operating over USB 3.
75564.082574 [HW]     I RX Gain 0 92.000000 (45.250000) => 46.750000 (max 76.000000)
```
<!-- /excerpt -->

`RX Gain` confirms the receive gain of section 3 (46.75 dB).

## 6. Run And Verify

Take the phone out of airplane mode. It finds the cell, registers and establishes its PDU session within a few seconds:

``` shell
docker-compose-host $: adb shell cmd connectivity airplane-mode disable
docker-compose-host $: adb shell getprop gsm.network.type
docker-compose-host $: adb shell ip -o -4 addr | grep 'inet 12\.1\.1\.'
```

<!-- excerpt:ue -->
```console
NR_SA
16: ccmni2    inet 12.1.1.130/8 scope global ccmni2
```
<!-- /excerpt -->

`NR_SA` confirms 5G standalone, and the address comes from the pool `12.1.1.128/25`. Then test the Internet access:

``` shell
docker-compose-host $: adb shell ping -c 5 8.8.8.8
```

<!-- excerpt:ping -->
```console
PING 8.8.8.8 (8.8.8.8) 56(84) bytes of data.
64 bytes from 8.8.8.8: icmp_seq=1 ttl=115 time=24.6 ms
64 bytes from 8.8.8.8: icmp_seq=2 ttl=115 time=58.6 ms
64 bytes from 8.8.8.8: icmp_seq=3 ttl=115 time=86.5 ms
64 bytes from 8.8.8.8: icmp_seq=4 ttl=115 time=55.6 ms
64 bytes from 8.8.8.8: icmp_seq=5 ttl=115 time=89.3 ms

--- 8.8.8.8 ping statistics ---
5 packets transmitted, 5 received, 0% packet loss, time 4007ms
rtt min/avg/max/mdev = 24.639/62.970/89.334/23.639 ms
```
<!-- /excerpt -->

**Throughput.** The phone's own `nc` is enough; `192.168.70.129` is the address of the host on the Docker bridge. Received bytes × 8 / 10 seconds is the bit rate:

``` shell
docker-compose-host $: timeout 14 nc -l 192.168.70.129 5501 < /dev/zero > /dev/null &
docker-compose-host $: adb shell 'timeout 10 nc 192.168.70.129 5501 | wc -c'      # downlink bytes
docker-compose-host $: timeout 14 nc -l 192.168.70.129 5502 | wc -c &             # uplink bytes
docker-compose-host $: adb shell 'timeout 10 nc 192.168.70.129 5502 < /dev/zero'
```

**Radio details on the phone.** Dial `*#*#4636#*#*` and open *Phone information*, or open the page with adb. It shows the network type `NR_SA` and the signal strength:

``` shell
docker-compose-host $: adb shell am start -n com.android.phone/.settings.RadioInfo
```

![Phone information page of the Moto G67](./images/LIBRESDR_PHONE_INFO.png)

The IMEI and the ICCID are covered in this picture: do the same before you share a screenshot. The network name `OpenAirInterface` is set by the application of section 4.2, because the AMF of this run does not send a name.

This page does not show the PLMN, the DNN and the IP address of the PDU session. Read them with adb, in this order:

``` shell
docker-compose-host $: adb shell getprop gsm.operator.numeric
docker-compose-host $: adb shell content query --uri content://telephony/carriers/preferapn --projection name:apn:numeric
docker-compose-host $: adb shell ip -o -4 addr | grep 'inet 12\.1\.1\.'
```

<!-- excerpt:phone -->
```console
99970
Row: 0 name=Lab5G, apn=internet, numeric=99970
15: ccmni1    inet 12.1.1.130/8 scope global ccmni1
```
<!-- /excerpt -->

The phone is in PLMN `99970`, uses the APN (DNN) `internet` and has the address `12.1.1.130`.

The cell details can also be read with adb:

``` shell
docker-compose-host $: adb shell dumpsys telephony.registry | grep -oE 'mPci = [^}]* mNci = [0-9]+' | head -1
```

<!-- excerpt:cell -->
```console
mPci = 0 mTac = 1 mNrArfcn = 632736 mBands = [78] mMcc = 999 mMnc = 70 mNci = 12345678
```
<!-- /excerpt -->

This is PLMN 999-70, TAC 1, band n78, NR-ARFCN 632736, PCI 0 and cell identity 12345678, as configured in the gNB. A free application such as [Network Survey](https://github.com/christianrowlands/android-network-survey) can show cell information on the phone.

## 7. Logs And Test Capture

Stop the capture and collect the logs of every container:

``` shell
docker-compose-host $: docker stop oai-pcap
docker-compose-host $: for nf in amf smf upf nrf ausf udm udr gnb ext-dn; do docker logs oai-$nf > /tmp/oai/libresdr/$nf.log 2>&1; done
```

> **Do not publish these files as they are.** The UDM and UDR logs and the capture contain the Ki and the OPc of the SIM card, the AMF log contains the IMEI of the phone, and the capture contains the user traffic of the phone.

In the files linked below, Ki, OPc and IMEI are replaced with zeros, and user-plane packets other than the ping test were removed. The capture is also filtered: TCP and SCTP packets without HTTP/2 or NGAP content were removed. Because of the replaced values, Wireshark reports wrong checksums if you enable their validation. Selected excerpts of this run follow; each line keeps the NF's own timestamp.

**gNB: RRC connection and initial NAS message of the phone**

<!-- excerpt:gnb-ue -->
```console
75574.878107 [NR_RRC] A [UL] (cellID bc614e, UE ID 1 RNTI f2ba) Received RRCSetupComplete (RRC_CONNECTED reached)
75574.878114 [NGAP]   I Selected PLMN in the NG Initial UE Message: MCC=999 MNC=70
75574.878126 [NGAP]   I UE 1: Selected AMF 'OAI-AMF' (assoc_id 266) through S-TMSI AMFSI 1 and selected PLMN MCC=999 MNC=70
75575.353131 [NR_RRC] A [UL] (cellID bc614e, UE ID 1 RNTI f2ba) Received Security Mode Complete
75575.438303 [NR_RRC] I Send message to ngap: NGAP_UE_CAPABILITIES_IND
75575.438348 [NR_RRC] I Send message to sctp: NGAP_InitialContextSetupResponse
75576.178669 [NR_RRC] A [UL] (cellID bc614e, UE ID 1 RNTI f2ba) Received RRCReconfigurationComplete
```
<!-- /excerpt -->

**UDM: resynchronisation of the sequence number** (3GPP TS 33.501 clause 6.1.3.3). The database starts with a low sequence number and the card was used in another network before. The phone reports a synchronisation failure, the UDM takes the value of the card (AUTS), and the next authentication succeeds. No action is needed:

<!-- excerpt:udm-resync -->
```console
[2026-12-29 05:50:29.066] [udm_ueau] [info] New SQN (for next round) = 000000000060
[2026-12-29 05:50:29.081] [udm_ueau] [info] Update sqn in Database
[2026-12-29 05:50:29.225] [udm_ueau] [info] Valid AUTS, generate new AV with SQNms
[2026-12-29 05:50:29.225] [udm_ueau] [info] Sequence Number {"lastIndexes":{"ausf":0},"sqn":"000000000281","sqnScheme":"NON_TIME_BASED"}
[2026-12-29 05:50:29.239] [udm_ueau] [info] New SQN (for next round) = 0000000002c1
[2026-12-29 05:50:29.244] [udm_ueau] [info] Update sqn in Database
```
<!-- /excerpt -->

**AUSF: authentication of the phone** (5G AKA, 3GPP TS 33.501 clause 6.1.3.2), main lines:

<!-- excerpt:ausf -->
```console
[2026-12-29 05:50:29.062] [ausf_app] [info] Received authInfo from AMF without ResynchronizationInfo IE
[2026-12-29 05:50:29.222] [ausf_app] [info] Received authInfo from AMF with ResynchronizationInfo IE
[2026-12-29 05:50:29.302] [ausf_server] [info] Received 5g_aka_confirmation Request
[2026-12-29 05:50:29.302] [ausf_app] [info] Authentication successful by home network!
[2026-12-29 05:50:29.313] [ausf_server] [info] Send 5g-aka-confirmation response to SEAF (Code 200)
```
<!-- /excerpt -->

**AMF: registration states of the UE.** The NAS messages are protected with 128-NIA2 (`0x2`); NEA0 (`0x0`) keeps them readable in the capture:

<!-- excerpt:amf-states -->
```console
[2026-12-29 05:50:29.061] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [IDENTIFICATION_RESPONSE_RECEIVED])
[2026-12-29 05:50:29.061] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [REGISTRATION_REQUEST_RECEIVED])
[2026-12-29 05:50:29.082] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [AUTHENTICATION_REQUEST_SENT])
[2026-12-29 05:50:29.141] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [AUTHENTICATION_FAILURE_RECEIVED])
[2026-12-29 05:50:29.141] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [AUTHENTICATION_REQUEST_SENT])
[2026-12-29 05:50:29.221] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [AUTHENTICATION_FAILURE_RECEIVED])
[2026-12-29 05:50:29.245] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [AUTHENTICATION_REQUEST_SENT])
[2026-12-29 05:50:29.301] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [AUTHENTICATION_RESPONSE_RECEIVED])
[2026-12-29 05:50:29.313] [amf_n1] [debug] Authentication successful by network!
[2026-12-29 05:50:29.313] [amf_n1] [debug] Selected AMF NEA: 0x0
[2026-12-29 05:50:29.313] [amf_n1] [debug] Selected AMF NIA: 0x2
[2026-12-29 05:50:29.313] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [SECURITY_MODE_COMMAND_SENT])
[2026-12-29 05:50:29.386] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [SECURITY_MODE_COMPLETE_RECEIVED])
[2026-12-29 05:50:29.390] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [REGISTRATION_ACCEPT_SENT_WITH_T3550])
[2026-12-29 05:50:29.622] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> 5GMM-REGISTERED (event: [REGISTRATION_COMPLETE_RECEIVED])
```
<!-- /excerpt -->

**AMF: the phone is registered in PLMN 999,70 through the gNB**

<!-- excerpt:amf-ues -->
```console
   |------------------------------------------------------------------------------------------------------------------------------------------------------------|
   |----------------------------------------------------------------------gNBs' Information---------------------------------------------------------------------|
   |  Index |               Status               |              Global Id             |              gNB Name              |                PLMN                |
   |    1   |              Connected             |               0x0E00               |            gnb-libresdr            |               999,70               |
   |------------------------------------------------------------------------------------------------------------------------------------------------------------|

   |-----------------------------------------------------------------------------------------------------------------------------------------------------------|
   |---------------------------------------------------------------------UEs' Information----------------------------------------------------------------------|
   |  Index |     5GMM State     |                IMSI/SUPI               |        GUTI        |   RAN UE NGAP ID   |   AMF UE NGAP ID   |        PLMN        |       Cell Id      |
   |    1   |   5GMM-REGISTERED  |             999700000190126            |99970010041896866773|        0x01        |        0x01        |       999,70       |      0000e014e     |
   |-----------------------------------------------------------------------------------------------------------------------------------------------------------|
```
<!-- /excerpt -->

**SMF: PDU session on DNN `internet`**

<!-- excerpt:smf -->
```console
[2026-12-29 05:50:30.289] [smf_app] [info] SMF context: 
 
SMF CONTEXT:
SUPI:				imsi-999700000190126
PDU SESSION:				
	PDU Session ID:			4
	DNN:			internet
	S-NSSAI:			sst, sd: 1, ffffff
	PDN type:		IPV4
	PAA IPv4:		12.1.1.130
	Default QFI:		No QFI available
	SEID:			1
	N3:
- UPF Graph Edge
  + Interface Type.............................: N3
  + NWI........................................: 
  + Uplink.....................................: No
  + PDR ID.....................................: 1
  + FAR ID.....................................: 2
```
<!-- /excerpt -->

**UPF: forwarding rules of the session** (3GPP TS 29.244)

<!-- excerpt:upf -->
```console
  ┌───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
  │                                                                                PDU SESSION RULES - Session 0x1                                                                                │
  ├────────┬───────┬───────┬───────┬───────┬───────┬────────────┬───────────┬─────────────────┬────────────┬────────────┬───────┬────────────────────────────────┬────────────────────────────────┤
  │  PDR   │  FAR  │  QER  │  URR  │  BAR  │  MAR  │ Precedence │ Direction │    UE IPv4      │   Action   │  Dest If   │  QFI  │       Create Outer Hdr         │       Remove Outer Hdr         │
  ├────────┼───────┼───────┼───────┼───────┼───────┼────────────┼───────────┼─────────────────┼────────────┼────────────┼───────┼────────────────────────────────┼────────────────────────────────┤
  │ 1      │ 1     │ -     │ -     │ -     │ -     │ 4294967295 │ UL        │ 12.1.1.130      │ FORW       │ CORE       │ -     │ -                              │ GTP TEID:0x1                   │
  │ 2      │ 2     │ -     │ -     │ -     │ -     │ 4294967295 │ DL        │ 12.1.1.130      │ FORW       │ ACCESS     │ -     │ GTP → 192.168.70.140:0xa279be1c │ -                              │
  └────────┴───────┴───────┴───────┴───────┴───────┴────────────┴───────────┴─────────────────┴────────────┴────────────┴───────┴────────────────────────────────┴────────────────────────────────┘
```
<!-- /excerpt -->

The UPF removes the N3 GTP-U header of uplink packets and sends them to the data network (`CORE`), and encapsulates downlink packets in GTP-U towards the gNB at `192.168.70.140` (`ACCESS`).

**gNB: radio quality of the phone during the test.** `BLER` is the share of repeated first transmissions, `MCS` the modulation and coding scheme:

<!-- excerpt:gnb-stats -->
```console
UE f2ba: dlsch_rounds 416/2/0/0, dlsch_errors 0, pucch0_DTX 0 (SNR 22.0+2.0) RSSI -57.5, BLER 0.005 MCS (1) 27 (Qm 8) CCE fail 71
UE f2ba: ulsch_rounds 744/106/0/0, ulsch_errors 0, ulsch_DTX 0, BLER 0.125 MCS (1) 17 (Qm 6 deltaMCS 0) NPRB 5 SNR 35.7 (+0.7) RSSI -44.8 CCE fail 0
```
<!-- /excerpt -->

**Packet capture: signalling of the registration and the PDU session**

``` shell
docker-compose-host $: tshark -r ../docs/results/libresdr/libresdr_oai.pcap -Y ngap
```

<!-- excerpt:pcap -->
```console
  75 192.168.70.140 -> 192.168.70.132 NGSetupRequest
  76 192.168.70.132 -> 192.168.70.140 NGSetupResponse
 109 192.168.70.140 -> 192.168.70.132 InitialUEMessage, Registration request [RRCEstablishmentCause=mps-PriorityAccess]
 110 192.168.70.132 -> 192.168.70.140 DownlinkNASTransport, Identity request
 111 192.168.70.140 -> 192.168.70.132 UplinkNASTransport, Identity response
 129 192.168.70.132 -> 192.168.70.140 DownlinkNASTransport, Authentication request
 130 192.168.70.140 -> 192.168.70.132 UplinkNASTransport, Authentication failure (ngKSI already in use)
 131 192.168.70.132 -> 192.168.70.140 DownlinkNASTransport, Authentication request
 132 192.168.70.140 -> 192.168.70.132 UplinkNASTransport, Authentication failure (Synch failure)
 157 192.168.70.132 -> 192.168.70.140 DownlinkNASTransport, Authentication request
 158 192.168.70.140 -> 192.168.70.132 UplinkNASTransport, Authentication response
 179 192.168.70.132 -> 192.168.70.140 DownlinkNASTransport, Security mode command
 180 192.168.70.140 -> 192.168.70.132 UplinkNASTransport
 191 192.168.70.132 -> 192.168.70.140 InitialContextSetupRequest
 192 192.168.70.140 -> 192.168.70.132 UERadioCapabilityInfoIndication
 193 192.168.70.140 -> 192.168.70.132 InitialContextSetupResponse
 194 192.168.70.140 -> 192.168.70.132 UplinkNASTransport
 195 192.168.70.140 -> 192.168.70.132 UplinkNASTransport
 213 192.168.70.132 -> 192.168.70.140 PDUSessionResourceSetupRequest
 214 192.168.70.140 -> 192.168.70.132 PDUSessionResourceSetupResponse
```
<!-- /excerpt -->

The complete logs and the capture of this run:

| Artifact | File |
| -------- | ---- |
| AMF | [amf.log](./results/libresdr/amf.log) |
| SMF | [smf.log](./results/libresdr/smf.log) |
| UPF | [upf.log](./results/libresdr/upf.log) |
| NRF | [nrf.log](./results/libresdr/nrf.log) |
| AUSF | [ausf.log](./results/libresdr/ausf.log) |
| UDM | [udm.log](./results/libresdr/udm.log) |
| UDR | [udr.log](./results/libresdr/udr.log) |
| gNB | [gnb.log](./results/libresdr/gnb.log) |
| Packet capture | [libresdr_oai.pcap](./results/libresdr/libresdr_oai.pcap) |

## 8. Cleanup

``` shell
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-libresdr.yaml down -t 5 -v
```

This stops the radio transmission. The option `-v` also removes the MySQL volume, which contains the keys of the SIM card. Run `provision_subscriber.sh` again after the next deployment.
