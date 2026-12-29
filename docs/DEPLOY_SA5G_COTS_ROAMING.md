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
      <b><font size = "5">OpenAirInterface 5G Core Network Roaming with a commercial phone using Docker Compose</font></b>
    </td>
  </tr>
</table>

# Roaming With A Commercial Phone

This tutorial shows **5G standalone roaming over the air**: an unmodified commercial phone with a SIM card of the **home PLMN 999/70** registers in the **visited PLMN 999/20**, whose OAI gNB uses a LibreSDR. The phone tests both roaming types on the same registration, and the APN selects the type:

| APN (DNN) | Roaming type | `lboRoamingAllowed` | SMF(s) | Phone address | Internet access |
| --------- | ------------ | ------------------- | ------ | ------------- | --------------- |
| `oai-hr` | Home-routed (HR) | `false` | V-SMF + H-SMF, N16 through the SEPPs | Home pool `12.2.1.128/25` | Home UPF, via N9 |
| `oai-lbo` | Local breakout (LBO) | `true` | Visited SMF only | Visited pool `12.1.1.0/25` | Visited UPF |

The home subscription decides: the visited AMF reads `lboRoamingAllowed` for the requested DNN from the home UDM (3GPP TS 29.503). The procedures are those of 3GPP TS 23.502 clauses 4.2.2.2, 4.3.2.2.1 (LBO) and 4.3.2.2.2 (HR).

![COTS UE roaming topology](./images/COTS_ROAMING.png)

<a href="./images/COTS_ROAMING_SETUP.jpg"><img src="./images/COTS_ROAMING_SETUP.jpg" alt="Lab setup: mini PC, LibreSDR with antennas, Moto G67 5G, SIM card and USB SIM card reader" width="900"></a>

From left to right: the PC that runs both core networks and the gNB, the LibreSDR with its antennas and the Moto G67 5G, which roams in the network 99920. In front: a sysmoISIM-SJA5 card and the USB SIM card reader. The phone screen is a screenshot of this lab, inserted into the photo of the LibreSDR tutorial, with the IMEI and the ICCID covered. The labels on the PC and the LibreSDR were added too.

The [HR](./DEPLOY_SA5G_HR_ROAMING.md) and [LBO](./DEPLOY_SA5G_LBO_ROAMING.md) roaming tutorials explain the same procedures in more detail, with a simulated RAN and UE.

## At A Glance

| Item | Value |
| ---- | ----- |
| Goal | Home-routed and local-breakout sessions of a commercial phone in a visited network |
| Home → visited PLMN | 999/70 → 999/20 |
| Radio | LibreSDR B220 mini (USRP B210 clone), band n78, 20 MHz, TAC 1 |
| Phone and SIM card | Moto G67 5G, sysmoISIM-SJA5 programmed for 999/70, with 999/20 in its operator PLMN list |
| Slice | SST 1, no SD |
| Working directory | `oai-cn5g-fed/docker-compose` |
| Compose file | `docker-compose-basic-nrf-cots-roaming.yaml` |
| Core configurations | `conf/roaming-cots/visited.yaml`, `conf/roaming-cots/home.yaml` |
| gNB configuration | `ran-conf/gnb.sa.band78.51prb.libresdr-roaming.conf` |
| Subscriber helper | `provision_roaming_subscriber.sh` |
| Result folder used below | `/tmp/oai/cots-roaming` |

**Reading time**: ~15 minutes

**Replication time**: ~2-3 hours, mostly building the images; ~10 minutes once the images exist.

**TABLE OF CONTENTS**

1. [Pre-Requisites](#1-pre-requisites)
2. [Build The Roaming Images](#2-build-the-roaming-images)
3. [Prepare The SIM Card And The Phone](#3-prepare-the-sim-card-and-the-phone)
4. [Deploy The Two PLMNs And The gNB](#4-deploy-the-two-plmns-and-the-gnb)
5. [Test Home-Routed Roaming](#5-test-home-routed-roaming)
6. [Test Local Breakout Roaming](#6-test-local-breakout-roaming)
7. [Test Both Roaming Types At The Same Time](#7-test-both-roaming-types-at-the-same-time)
8. [Logs And Test Capture](#8-logs-and-test-capture)
9. [Cleanup](#9-cleanup)

## 1. Pre-Requisites

Complete the [deployment pre-requisites](./DEPLOY_PRE_REQUISITES.md) first. This lab also needs Git, the Docker `buildx` plugin, Python 3 with PyYAML, `adb` with USB debugging enabled on the phone, and `nc` (netcat).

**Radio, SIM card and phone.** Prepare them as in sections 1 to 4 of the [LibreSDR tutorial](https://github.com/openairinterface/oai-cn5g-fed/blob/libresdr-tutorial/docs/DEPLOY_SA5G_LIBRESDR.md): the FPGA image and the FX3 firmware in `libresdr-uhd-images/`, the SIM card for PLMN 999/70, and 5G SA allowed on the phone. That tutorial also explains the radio settings, which are the same here. Only the PLMN and the addresses differ in the gNB configuration.

All commands below run from the `docker-compose` folder. Replace `docker-compose` with `docker compose` if you use the plugin. Create the result folder:

``` shell
docker-compose-host $: rm -rf /tmp/oai/cots-roaming && mkdir -p /tmp/oai/cots-roaming && chmod 777 /tmp/oai/cots-roaming
```

The certificates under `conf/roaming/certs` are lab fixtures. Do not use them outside this lab.

## 2. Build The Roaming Images

The roaming features are not yet in `develop`. One set of images serves both roaming types: the `hr-roaming-support` AMF and SMF handle local breakout too. The [build helper](../docker-compose/build_roaming_images.sh) builds them, and also UERANSIM, which this tutorial does not use:

``` shell
docker-compose-host $: IMAGE_TAG=roaming-hr ./build_roaming_images.sh
```

The recorded run used these sources. The helper builds the latest commit of each branch and writes the commits to a manifest:

| Image | Branch | Commit of the recorded run |
| ----- | ------ | -------------------------- |
| `oai-nrf:roaming-hr` | `lbo-roaming-support` | `ad048fd1c1f6e00c604e84471cb65970f86ac74a` |
| `oai-udr:roaming-hr` | `lbo-roaming-support` | `2d3cbc4184db9d4ed08b9f7007d9765b867ba7ec` |
| `oai-udm:roaming-hr` | `lbo-roaming-support` | `9df192e74cf3a8ecac931cc92946110a99eb16f6` |
| `oai-amf:roaming-hr` | `hr-roaming-support` | `c6e7487373962b3f508e561b0d26cc2f66aca38a` |
| `oai-smf:roaming-hr` | `hr-roaming-support` | `32a13f774d9c4e9e78e258073b628539b6ea7e98` |
| `oai-upf:roaming-hr` | `hr-roaming-support` | `ef099c3d417349b047c7fb31c26cf27669b39e3a` |
| `oai-sepp:roaming-hr` | `roaming-support` | `be68cad3470fe86bb5a5301ad65660c4080471d3` |

The AUSF and the gNB are the official `develop` images from Docker Hub.

## 3. Prepare The SIM Card And The Phone

### 3.1 SIM Card

The card is programmed for the home PLMN 999/70. For roaming, the home operator also writes its roaming partners in the operator PLMN list of the card (`EF.OPLMNwAcT`, 3GPP TS 31.102 clause 4.2.53). Add the visited PLMN 999/20 with the access technology NG-RAN (5G).

Insert the card into the USB reader and open `pySim-shell.py` (use `-p 0` instead of `-d` and `-b` for a PC/SC reader):

``` shell
docker-compose-host $: ./pySim-shell.py -d /dev/ttyUSB0 -b 9600
```

**Step 1: look at the current content.** Entries shown as `null` are free. Keep a copy of the output:

``` shell
pySIM-shell (00:MF)> select ADF.USIM/EF.OPLMNwAcT
pySIM-shell (00:MF/ADF.USIM/EF.OPLMNwAcT)> read_binary
pySIM-shell (00:MF/ADF.USIM/EF.OPLMNwAcT)> read_binary_decoded
```

On the card of this run, all 12 entries were free.

**Step 2: write 999/20 into the first entry.** This replaces the first entry, so check in step 1 that it is free:

``` shell
pySIM-shell (00:MF/ADF.USIM/EF.OPLMNwAcT)> verify_adm <ADM1>
pySIM-shell (00:MF/ADF.USIM/EF.OPLMNwAcT)> update_binary --offset 0 99f9020800
```

`99f902` is the PLMN 999/20 and `0800` is the access technology NG-RAN.

> Three wrong ADM1 attempts can lock the card permanently.

**Step 3: verify the content of the card**

``` shell
pySIM-shell (00:MF/ADF.USIM/EF.OPLMNwAcT)> read_binary
pySIM-shell (00:MF/ADF.USIM/EF.OPLMNwAcT)> read_binary_decoded
```

<!-- excerpt:sim -->
```console
99f9020800ffffff0000ffffff0000ffffff0000ffffff0000ffffff0000ffffff0000ffffff0000ffffff0000ffffff0000ffffff0000ffffff0000
[
    {
        "mcc": "999",
        "mnc": "20",
        "act": [
            "NG-RAN"
        ]
    },
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null,
    null
]
```
<!-- /excerpt -->

**Step 4: check the forbidden list.** The phone stores there the networks that rejected it, and does not select them automatically again. 999/20 must not be in this list:

``` shell
pySIM-shell (00:MF/ADF.USIM/EF.OPLMNwAcT)> select ADF.USIM/EF.FPLMN
pySIM-shell (00:MF/ADF.USIM/EF.FPLMN)> read_binary_decoded
```

On the card of this run, the list contained commercial networks of the area that had rejected the card before, and not 999/20. Put the card back into the phone.

### 3.2 How The Phone Selects The Network

The gNB broadcasts its PLMN 999/20. In automatic mode, the phone tries the networks that it finds in this order (3GPP TS 23.122 clause 4.4.3.1), without those of the forbidden list:

1. the last registered network, or the home network;
2. the networks of the user list of the card (`EF.PLMNwAcT`), then of the operator list (`EF.OPLMNwAcT`);
3. any other network with a good signal, in random order, then the remaining ones by signal quality.

The operator list is therefore a preference, not a permission: earlier runs of this lab with an empty list also registered in 999/20, by rule 3. The network decides who is admitted. Here the visited AMF accepts the phone because the home network authenticates it through the SEPPs.

### 3.3 Phone

**APNs.** In the access point names of the SIM card, add two entries, `oai-hr` and `oai-lbo`. For both, set *APN type* to `default,supl`, and *APN protocol* and *APN roaming protocol* to IPv4. Select `oai-hr`:

![The two roaming APNs on the phone, with oai-hr selected](./images/COTS_ROAMING_APN.png)

Android opens one connection for normal Internet traffic (type `default`) at a time. With this type for both APNs, the selected APN is used: `oai-hr` in section 5 and `oai-lbo` in section 6. Section 7 uses two types to open both sessions at the same time.

Read the identifiers of the two APNs, to switch between them with `adb` later:

``` shell
docker-compose-host $: adb shell content query --uri content://telephony/carriers --projection _id:apn | grep oai-
```

**Data roaming.** Turn on *Roaming* in the settings of the SIM card, or with adb, where `<SUB_ID>` is the subscription identifier of the SIM card (`2` in this run; `adb shell dumpsys isub` lists it):

``` shell
docker-compose-host $: adb shell settings put global data_roaming<SUB_ID> 1
```

Without it, the phone registers in the visited network but does not open a session.

**5G SA application.** The application of the LibreSDR tutorial is needed only if the phone does not allow 5G SA. For this test, replace its line `setName("OpenAirInterface")` with `setName(null)`, because Android keeps a name that was set before. The operator name replaces the names of the SIM card and of the network, and Android treats a network with the same country code (MCC) and the same name as home. Results with the Moto G67 and the APN `oai-hr`:

| Application | Data roaming | Android shows roaming | Session |
| ----------- | ------------ | --------------------- | ------- |
| No operator name (used below) | Off | Yes | None |
| No operator name (used below) | On | Yes | `12.2.1.130` |
| With an operator name | Off | **No** | `12.2.1.130` |

To keep an operator name and see real roaming, add this line to `onLoadConfig` of the application:

``` java
b.putStringArray("roaming_operator_string_array", new String[]{"99920"}); // always roaming in the visited PLMN
```

Turn off Wi-Fi for the tests.

## 4. Deploy The Two PLMNs And The gNB

| Network | Bridge | Subnet | Used by |
| ------- | ------ | ------ | ------- |
| `oai-public-net-visited` | `cn5g-visited` | `192.168.71.0/24` | Visited PLMN 999/20: NFs and gNB |
| `oai-public-roam` | `cn5g-roam` | `192.168.72.0/24` | Between the PLMNs: N32 of the SEPPs and N9 of the UPFs |
| `oai-public-net-home` | `cn5g-home` | `192.168.73.0/24` | Home PLMN 999/70: NFs |

**Step 1: put the phone in airplane mode, start the capture, deploy both cores and connect the UPFs for N9.** Run the N9 helper before the phone connects:

``` shell
docker-compose-host $: adb shell cmd connectivity airplane-mode enable
docker-compose-host $: python3 capture_roaming_pcap.py --compose docker-compose-basic-nrf-cots-roaming.yaml --output /tmp/oai/cots-roaming/cots-roaming.pcap > /tmp/oai/cots-roaming/pcap.log 2>&1 &
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-cots-roaming.yaml up -d --scale oai-gnb=0
docker-compose-host $: python3 setup_n9_routing.py --compose docker-compose-basic-nrf-cots-roaming.yaml
```

<!-- excerpt:n9 -->
```console
oai-upf-visited: connected to oai-public-roam as 192.168.72.139
oai-upf-home: connected to oai-public-roam as 192.168.72.239
oai-upf-visited: N9 to oai-upf-home GTP-U 192.168.73.139 via 192.168.72.239
oai-upf-home: N9 to oai-upf-visited GTP-U 192.168.71.139 via 192.168.72.139
```
<!-- /excerpt -->

The capture stops by itself after 240 seconds.

**Step 2: check that all NFs are healthy**

``` shell
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-cots-roaming.yaml ps
```

<!-- excerpt:health -->
```console
amf.5gc.mnc20.mcc999.3gppnetwork.org      Up (healthy)
amf.5gc.mnc70.mcc999.3gppnetwork.org      Up (healthy)
ausf.5gc.mnc20.mcc999.3gppnetwork.org     Up (healthy)
ausf.5gc.mnc70.mcc999.3gppnetwork.org     Up (healthy)
mysql-home                                Up
mysql-visited                             Up
nrf.5gc.mnc20.mcc999.3gppnetwork.org      Up (healthy)
nrf.5gc.mnc70.mcc999.3gppnetwork.org      Up (healthy)
sepp.5gc.mnc20.mcc999.3gppnetwork.org     Up (healthy)
sepp.5gc.mnc70.mcc999.3gppnetwork.org     Up (healthy)
smf.5gc.mnc20.mcc999.3gppnetwork.org      Up (healthy)
smf.5gc.mnc70.mcc999.3gppnetwork.org      Up (healthy)
udm.5gc.mnc20.mcc999.3gppnetwork.org      Up (healthy)
udm.5gc.mnc70.mcc999.3gppnetwork.org      Up (healthy)
udr.5gc.mnc20.mcc999.3gppnetwork.org      Up (healthy)
udr.5gc.mnc70.mcc999.3gppnetwork.org      Up (healthy)
upf.5gc.mnc20.mcc999.3gppnetwork.org      Up (healthy)
upf.5gc.mnc70.mcc999.3gppnetwork.org      Up (healthy)
```
<!-- /excerpt -->

**Step 3: add the SIM card to the home database.** The [helper](../docker-compose/provision_roaming_subscriber.sh) writes the keys and the subscription of both DNNs. Start the line with a space to keep the keys out of the shell history (`HISTCONTROL=ignorespace`):

``` shell
docker-compose-host $:  IMSI=<IMSI> KI=<KI> OPC=<OPC> ./provision_roaming_subscriber.sh
```

<!-- excerpt:provision -->
```console
imsi	serving_plmn	smf_selection
999700000190126	99920	{"1": {"dnnInfos": [{"dnn": "oai-hr", "lboRoamingAllowed": false, "defaultDnnIndicator": true}, {"dnn": "oai-lbo", "lboRoamingAllowed": true}]}, "1-ffffff": {"dnnInfos": [{"dnn": "oai-hr", "lboRoamingAllowed": false, "defaultDnnIndicator": true}, {"dnn": "oai-lbo", "lboRoamingAllowed": true}]}}
999700000190126	99970	{"1": {"dnnInfos": [{"dnn": "oai-hr", "lboRoamingAllowed": false, "defaultDnnIndicator": true}, {"dnn": "oai-lbo", "lboRoamingAllowed": true}]}, "1-ffffff": {"dnnInfos": [{"dnn": "oai-hr", "lboRoamingAllowed": false, "defaultDnnIndicator": true}, {"dnn": "oai-lbo", "lboRoamingAllowed": true}]}}
```
<!-- /excerpt -->

The slice has no SD, and the AMF and the SMF look up such a slice with SD `FFFFFF`. The subscription therefore needs the key `1-ffffff`. Without it, the AMF does not find the permission for local breakout and routes `oai-lbo` through the home network.

**Step 4: start the gNB**

``` shell
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-cots-roaming.yaml up -d oai-gnb
docker-compose-host $: docker logs oai-gnb 2>&1 | grep -E 'Detected Device|Operating over|RX Gain|NGSetup'
```

<!-- excerpt:gnb -->
```console
92187.866596 [NGAP]   A Send NGSetupRequest to AMF
92187.867096 [NGAP]   A Received NGSetupResponse from AMF
[INFO] [B200] Detected Device: B210
[INFO] [B200] Operating over USB 3.
92189.565630 [HW]     I RX Gain 0 92.000000 (45.250000) => 46.750000 (max 76.000000)
```
<!-- /excerpt -->

## 5. Test Home-Routed Roaming

With the APN `oai-hr` selected, take the phone out of airplane mode. After a few seconds, check the network and the address:

``` shell
docker-compose-host $: adb shell cmd connectivity airplane-mode disable
docker-compose-host $: adb shell getprop gsm.operator.numeric
docker-compose-host $: adb shell ip -o -4 addr | grep 'inet 12\.'
```

The phone is in the visited network `99920` and has the address `12.2.1.130`, from the **home** pool. Test the Internet access:

``` shell
docker-compose-host $: adb shell ping -c 5 8.8.8.8
docker-compose-host $: adb shell ping -c 3 google.com
```

<!-- excerpt:ping-hr -->
```console
PING 8.8.8.8 (8.8.8.8) 56(84) bytes of data.
64 bytes from 8.8.8.8: icmp_seq=1 ttl=115 time=60.0 ms
64 bytes from 8.8.8.8: icmp_seq=2 ttl=115 time=128 ms
64 bytes from 8.8.8.8: icmp_seq=3 ttl=115 time=128 ms
64 bytes from 8.8.8.8: icmp_seq=4 ttl=115 time=61.6 ms
64 bytes from 8.8.8.8: icmp_seq=5 ttl=115 time=65.3 ms

--- 8.8.8.8 ping statistics ---
5 packets transmitted, 5 received, 0% packet loss, time 4006ms
rtt min/avg/max/mdev = 60.026/88.766/128.494/32.385 ms
PING google.com (192.178.193.100) 56(84) bytes of data.
64 bytes from ly-in-f100.1e100.net (192.178.193.100): icmp_seq=1 ttl=111 time=102 ms
64 bytes from ly-in-f100.1e100.net (192.178.193.100): icmp_seq=2 ttl=111 time=61.9 ms
64 bytes from ly-in-f100.1e100.net (192.178.193.100): icmp_seq=3 ttl=111 time=119 ms

--- google.com ping statistics ---
3 packets transmitted, 3 received, 0% packet loss, time 2004ms
rtt min/avg/max/mdev = 61.984/94.797/119.982/24.286 ms
```
<!-- /excerpt -->

Android reports that the phone is roaming (`true` for the SIM slot of the card):

``` shell
docker-compose-host $: adb shell getprop gsm.operator.isroaming
```

<!-- excerpt:phone -->
```console
gsm.operator.numeric: 99920,
gsm.operator.isroaming: true,false
```
<!-- /excerpt -->

## 6. Test Local Breakout Roaming

Select the APN `oai-lbo` in the menu of the phone, or with `adb` and the identifier of section 3. The phone stays registered, releases the home-routed session and opens a new one.

![The two roaming APNs on the phone, with oai-lbo selected](./images/COTS_ROAMING_APN_LBO.png)

``` shell
docker-compose-host $: adb shell content update --uri content://telephony/carriers/preferapn --bind apn_id:i:<ID>
docker-compose-host $: adb shell ip -o -4 addr | grep 'inet 12\.'
docker-compose-host $: adb shell ping -c 5 8.8.8.8
docker-compose-host $: adb shell ping -c 3 google.com
```

The address is now `12.1.1.2`, from the **visited** pool:

<!-- excerpt:ping-lbo -->
```console
PING 8.8.8.8 (8.8.8.8) 56(84) bytes of data.
64 bytes from 8.8.8.8: icmp_seq=1 ttl=115 time=31.8 ms
64 bytes from 8.8.8.8: icmp_seq=2 ttl=115 time=48.5 ms
64 bytes from 8.8.8.8: icmp_seq=3 ttl=115 time=142 ms
64 bytes from 8.8.8.8: icmp_seq=4 ttl=115 time=103 ms
64 bytes from 8.8.8.8: icmp_seq=5 ttl=115 time=42.6 ms

--- 8.8.8.8 ping statistics ---
5 packets transmitted, 5 received, 0% packet loss, time 4010ms
rtt min/avg/max/mdev = 31.850/73.793/142.039/42.243 ms
PING google.com (192.178.193.102) 56(84) bytes of data.
64 bytes from ly-in-f102.1e100.net (192.178.193.102): icmp_seq=1 ttl=112 time=70.0 ms
64 bytes from ly-in-f102.1e100.net (192.178.193.102): icmp_seq=2 ttl=112 time=64.2 ms
64 bytes from ly-in-f102.1e100.net (192.178.193.102): icmp_seq=3 ttl=112 time=137 ms

--- google.com ping statistics ---
3 packets transmitted, 3 received, 0% packet loss, time 2004ms
rtt min/avg/max/mdev = 64.211/90.644/137.686/33.349 ms
```
<!-- /excerpt -->

**Compare the two paths.** The user traffic crosses the inter-PLMN network only when it is home-routed. Read the bytes sent by the visited UPF on this network before and after a ping of 10 packets of 1200 bytes (`eth1` is its interface in `cn5g-roam`; check the addresses with `ip addr` in the container):

``` shell
docker-compose-host $: docker exec upf.5gc.mnc20.mcc999.3gppnetwork.org cat /sys/class/net/eth1/statistics/tx_bytes
```

Do not use the counters of the bridge `cn5g-roam` on the host: they count this traffic only while a capture runs.

**Throughput.** The phone's own `nc` is enough. The host address is `192.168.73.1` for `oai-hr` and `192.168.71.1` for `oai-lbo`. Received bytes × 8 / 9 seconds is the bit rate:

``` shell
docker-compose-host $: timeout 11 nc -l <HOST> 5501 < /dev/zero > /dev/null &
docker-compose-host $: adb shell 'timeout 9 nc <HOST> 5501 | wc -c'      # downlink bytes
docker-compose-host $: timeout 11 nc -l <HOST> 5502 | wc -c &            # uplink bytes
docker-compose-host $: adb shell 'timeout 9 nc <HOST> 5502 < /dev/zero'
```

Results (the N9 bytes were measured in a second run of the same setup):

| | `oai-hr` (home-routed) | `oai-lbo` (local breakout) |
| - | ---------------------- | -------------------------- |
| Phone address | 12.2.1.130 | 12.1.1.2 |
| Time until the address was assigned | 2.4 s | 2.9 s |
| N9 bytes sent by the visited UPF for 10 pings of 1200 bytes | 12,860 | 0 |
| Average time of these pings | 86 ms | 69 ms |
| Downlink | 49 Mbit/s | 46 Mbit/s |
| Uplink | 18 Mbit/s | 18 Mbit/s |

These times and rates depend mainly on the radio: another run of the same setup gave 61 Mbit/s (`oai-hr`) and 69 Mbit/s (`oai-lbo`) in downlink. They do not measure the difference between the two paths, also because both networks run on the same PC here.

> **Use the APN menu, not airplane mode, to change the roaming type.** After airplane mode, this AMF version can reject the phone (`Authentication Reject`): it proposes a key set identifier that is still in use, and then loses the RAND needed for the resynchronisation. If the phone stays without service, turn airplane mode on and off once more.

## 7. Test Both Roaming Types At The Same Time

This test is optional. A phone can have several PDU sessions with different APNs. Android opens a second one if the APN has another type and an application requests this type. Here `oai-lbo` carries the normal Internet traffic (`default`) and `oai-hr` is the second connection (`supl`). Android lets a normal application request only a few types, such as `supl` and `mms`; most others, such as `ims`, `mcx` and `enterprise`, are reserved for system and operator applications.

**Step 1: change the APN types.** Set *APN type* of `oai-hr` to `supl` and of `oai-lbo` to `default`, and select `oai-lbo`. Remove `supl` from the other APNs of the SIM card, otherwise Android can choose one of them. An APN without the type `default`, here `oai-hr`, has no selection button in the menu:

![The two roaming APNs on the phone: oai-lbo selected, oai-hr without a selection button](./images/COTS_ROAMING_APN_BOTH.png)

**Step 2: install an application that requests the second connection.** Build it in the same way as the application of the LibreSDR tutorial. Any signing key works:

<details>
<summary>AndroidManifest.xml and Main.java</summary>

``` xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="lab.dual" android:versionCode="1" android:versionName="1">
  <uses-sdk android:minSdkVersion="29" android:targetSdkVersion="34"/>
  <uses-permission android:name="android.permission.INTERNET"/>
  <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
  <uses-permission android:name="android.permission.CHANGE_NETWORK_STATE"/>
  <application android:label="Second APN">
    <activity android:name=".Main" android:exported="true">
      <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
    </activity>
  </application>
</manifest>
```

``` java
package lab.dual;
import android.app.Activity;
import android.net.*;
import android.os.Bundle;
import android.util.Log;
import android.widget.TextView;
/** Keeps a second mobile data connection (APN type supl) open next to the default one while the app is open. */
public class Main extends Activity {
  private ConnectivityManager cm; private TextView v;
  private final ConnectivityManager.NetworkCallback cb = new ConnectivityManager.NetworkCallback() {
    @Override public void onLinkPropertiesChanged(Network n, LinkProperties p) { show("supl: " + p.getInterfaceName() + " " + p.getLinkAddresses()); }
    @Override public void onLost(Network n) { show("supl: lost"); }
  };
  private void show(String s) { Log.i("LabDual", s); runOnUiThread(() -> v.append(s + "\n")); }
  @Override protected void onCreate(Bundle b) {
    super.onCreate(b); v = new TextView(this); v.setPadding(40, 300, 40, 40); v.setTextSize(18); setContentView(v);
    cm = getSystemService(ConnectivityManager.class);
    cm.requestNetwork(new NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_CELLULAR)
        .addCapability(NetworkCapabilities.NET_CAPABILITY_SUPL).removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).build(), cb);
    show("supl: requested");
  }
  @Override protected void onDestroy() { cm.unregisterNetworkCallback(cb); super.onDestroy(); }
}
```

</details>

**Step 3: start it and check the addresses.** The second session stays open while the application is open:

``` shell
docker-compose-host $: adb shell am start -n lab.dual/.Main
docker-compose-host $: adb shell ip -o -4 addr | grep 'inet 12\.'
```

<!-- excerpt:dual-addr -->
```console
ccmni1: inet 12.1.1.2/8
ccmni2: inet 12.2.1.130/8
```
<!-- /excerpt -->

The phone now has an address of the home pool and one of the visited pool.

**Step 4: use both sessions at the same time.** The phone selects the session by interface, not by destination: normal applications use the `default` APN, and an application must bind its traffic to the second connection. Give the interface name to `ping`, not the address. The names can change with each connection:

``` shell
docker-compose-host $: adb shell 'ping -I ccmni2 -c 5 -i 0.5 8.8.8.8 & ping -I ccmni1 -c 5 -i 0.5 8.8.8.8; wait'
```

<!-- excerpt:dual-ping -->
```console
PING 8.8.8.8 (8.8.8.8) from 12.2.1.130 ccmni2: 56(84) bytes of data.
5 packets transmitted, 5 received, 0% packet loss, time 2005ms
rtt min/avg/max/mdev = 29.829/54.257/75.835/18.416 ms
PING 8.8.8.8 (8.8.8.8) from 12.1.1.2 ccmni1: 56(84) bytes of data.
5 packets transmitted, 5 received, 0% packet loss, time 2003ms
rtt min/avg/max/mdev = 28.933/53.424/73.643/18.246 ms
```
<!-- /excerpt -->

**Step 5: compare the routes.** Pings with a TTL of 1 and 2 show the first two hops of each session:

``` shell
docker-compose-host $: adb shell ping -I <INTERFACE> -c 1 -t <TTL> 8.8.8.8
```

<!-- excerpt:dual-hops -->
```console
ccmni2 ttl 1: From 12.2.1.129: Time to live exceeded
ccmni2 ttl 2: From 192.168.73.1: Time to live exceeded
ccmni1 ttl 1: From 12.1.1.129: Time to live exceeded
ccmni1 ttl 2: From 192.168.71.1: Time to live exceeded
```
<!-- /excerpt -->

| Session | Hop 1: UPF that gives access to the Internet | Hop 2: host of this network |
| ------- | -------------------------------------------- | --------------------------- |
| `oai-hr` (`ccmni2`) | `12.2.1.129`, home UPF | `192.168.73.1`, home PLMN |
| `oai-lbo` (`ccmni1`) | `12.1.1.129`, visited UPF | `192.168.71.1`, visited PLMN |

**Step 6: check the GTP packets.** Both sessions have their own N3 tunnel (TEID) between the gNB (`192.168.71.140`) and the visited UPF (`192.168.71.139`). Only the home-routed packets also cross N9 to the home UPF (`192.168.73.139`):

<!-- excerpt:dual-pcap -->
```console
1  192.168.71.140,12.2.1.130  192.168.71.139,8.8.8.8  0x00000002  Echo (ping) request  id=0x002b, seq=1/256, ttl=64
2  192.168.71.140,12.1.1.2  192.168.71.139,8.8.8.8  0x00000001  Echo (ping) request  id=0x002c, seq=1/256, ttl=64
3  192.168.71.139,12.2.1.130  192.168.73.139,8.8.8.8  0x00000001  Echo (ping) request  id=0x002b, seq=1/256, ttl=64
4  192.168.71.139,8.8.8.8  192.168.71.140,12.1.1.2  0x8adb52c9  Echo (ping) reply    id=0x002c, seq=1/256, ttl=115
5  192.168.73.139,8.8.8.8  192.168.71.139,12.2.1.130  0x00000003  Echo (ping) reply    id=0x002b, seq=1/256, ttl=115
6  192.168.71.139,8.8.8.8  192.168.71.140,12.2.1.130  0x8793719f  Echo (ping) reply    id=0x002b, seq=1/256, ttl=115
```
<!-- /excerpt -->

The capture with all these pings: [cots-roaming-both.pcap](./results/roaming/cots/cots-roaming-both.pcap)

Afterwards, close the application, set the APN types back to `default,supl` and uninstall it with `adb uninstall lab.dual`.

## 8. Logs And Test Capture

Collect the logs of every container:

``` shell
docker-compose-host $: python3 capture_roaming_logs.py --compose docker-compose-basic-nrf-cots-roaming.yaml --output /tmp/oai/cots-roaming/logs
```

> **Do not publish these files as they are.** They contain the Ki and the OPc of the SIM card, the IMEI of the phone and its user traffic.

In the files linked below, Ki, OPc and IMEI are replaced with zeros, and user traffic other than the ping test was removed. Selected excerpts follow.

### 8.1 Registration

**Visited SEPP: N32-c handshake with the home SEPP** (3GPP TS 29.573 clause 5.2)

<!-- excerpt:sepp -->
```console
[2026-12-29 10:27:09.236] [sepp_app] [info] Selected Security Capability: PRINS
[2026-12-29 10:27:09.236] [sepp_app] [info] N32-c capability exchange succeeded with http://sepp.5gc.mnc70.mcc999.3gppnetwork.org:8080/n32c-handshake/v1/exchange-capability
[2026-12-29 10:27:09.237] [sepp_app] [info] Negotiated JWE cipher: A128GCM
[2026-12-29 10:27:09.237] [sepp_app] [info] Negotiated JWS cipher: ES256
[2026-12-29 10:27:09.237] [sepp_app] [info] N32-c Parameter Exchange successfully established
```
<!-- /excerpt -->

**Visited AMF: registration of the phone.** The requests to the home AUSF and UDM go through the SEPPs:

<!-- excerpt:amf-reg -->
```console
[2026-12-29 10:27:27.494] [amf_sbi] [info] Route roaming NF request through local SEPP http://sepp.5gc.mnc20.mcc999.3gppnetwork.org:8080/nausf-auth/v1/ue-authentications
[2026-12-29 10:27:27.569] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [AUTHENTICATION_FAILURE_RECEIVED])
[2026-12-29 10:27:27.573] [amf_sbi] [info] Route roaming NF request through local SEPP http://sepp.5gc.mnc20.mcc999.3gppnetwork.org:8080/nausf-auth/v1/ue-authentications
[2026-12-29 10:27:27.649] [amf_sbi] [info] Route roaming NF request through local SEPP http://sepp.5gc.mnc20.mcc999.3gppnetwork.org:8080/nausf-auth/v1/ue-authentications/51ec0f1574fe80004ea86438cd8ca429/5g-aka-confirmation
[2026-12-29 10:27:27.734] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> COMM-PROC-INIT (event: [SECURITY_MODE_COMPLETE_RECEIVED])
[2026-12-29 10:27:27.739] [amf_sbi] [info] Route roaming NF request through local SEPP http://sepp.5gc.mnc20.mcc999.3gppnetwork.org:8080/nudm-sdm/v1/imsi-999700000190126/nssai?plmn-id={"mcc":"999","mnc":"20"}
[2026-12-29 10:27:27.969] [amf_n1] [info] 5GMM state transition: COMM-PROC-INIT -> 5GMM-REGISTERED (event: [REGISTRATION_COMPLETE_RECEIVED])
```
<!-- /excerpt -->

The authentication failure is expected at the first connection: the database starts with a low sequence number, the home UDM takes the value of the SIM card (AUTS) and the next authentication succeeds:

<!-- excerpt:udm -->
```console
[2026-12-29 10:27:27.499] [udm_ueau] [info] New SQN (for next round) = 000000000060
[2026-12-29 10:27:27.577] [udm_ueau] [info] Valid AUTS, generate new AV with SQNms
[2026-12-29 10:27:27.577] [udm_ueau] [info] Sequence Number {"lastIndexes":{"ausf":0},"sqn":"0000000006c1","sqnScheme":"NON_TIME_BASED"}
[2026-12-29 10:27:27.585] [udm_ueau] [info] New SQN (for next round) = 000000000701
```
<!-- /excerpt -->

### 8.2 Home-Routed Session

**Visited AMF: the home subscription does not allow local breakout for `oai-hr`**

<!-- excerpt:amf-hr -->
```console
[2026-12-29 10:27:29.377] [amf_sbi] [info] LBO not authorized by home subscription for DNN oai-hr: home-routed PDU session, H-SMF http://smf.5gc.mnc70.mcc999.3gppnetwork.org:8080/nsmf-pdusession/v1
```
<!-- /excerpt -->

**Visited SMF (V-SMF): the session is created on the home SMF over N16**

<!-- excerpt:vsmf -->
```console
[2026-12-29 10:27:29.378] [smf_app] [info] Home-routed PDU session: UE address to be allocated by the H-SMF
[2026-12-29 10:27:29.379] [smf_app] [info] Home-routed PDU session: Nsmf_PDUSession_Create to H-SMF http://smf.5gc.mnc70.mcc999.3gppnetwork.org:8080/nsmf-pdusession/v1, V-UPF N9 F-TEID ID 0x2 - IP: 192.168.71.139
[2026-12-29 10:27:29.379] [smf_sbi] [info] Send inter-PLMN request to http://smf.5gc.mnc70.mcc999.3gppnetwork.org:8080 via local SEPP http://sepp.5gc.mnc20.mcc999.3gppnetwork.org:8080
[2026-12-29 10:27:29.387] [smf_app] [info] Home-routed PDU session created on the H-SMF: http://smf.5gc.mnc70.mcc999.3gppnetwork.org:8080/nsmf-pdusession/v1/pdu-sessions/974241685, UE IPv4 12.2.1.130, H-UPF N9 F-TEID ID 0x1 - IP: 192.168.73.139, Session AMBR UL 200Mbps DL 400Mbps, 5QI 9
[2026-12-29 10:27:29.387] [smf_app] [info] Home-routed PDU session: UE IPv4 Address 12.2.1.130 allocated by the H-SMF
[2026-12-29 10:27:40.876] [smf_sbi] [info] Send inter-PLMN request to http://smf.5gc.mnc70.mcc999.3gppnetwork.org:8080 via local SEPP http://sepp.5gc.mnc20.mcc999.3gppnetwork.org:8080
```
<!-- /excerpt -->

**Home SMF (H-SMF): it allocates the address of the phone**

<!-- excerpt:hsmf -->
```console
[2026-12-29 10:27:29.381] [smf_app] [info] Handle Nsmf_PDUSession_Create from V-SMF (home-routed PDU session), SUPI imsi-999700000190126, PDU Session ID 5, DNN oai-hr, serving PLMN 99920, V-UPF N9 TEID 0x2 IP 192.168.71.139
[2026-12-29 10:27:29.385] [smf_app] [info] Home-routed PDU session: reply to the V-SMF, UE IPv4 12.2.1.130, H-UPF N9 F-TEID ID 0x1 - IP: 192.168.73.139, resource http://smf.5gc.mnc70.mcc999.3gppnetwork.org:8080/nsmf-pdusession/v1/pdu-sessions/974241685
```
<!-- /excerpt -->

**Visited UPF (V-UPF): uplink packets go over N9 to the H-UPF** at `192.168.73.139`, downlink packets to the gNB at `192.168.71.140`

<!-- excerpt:vupf -->
```console
  │                                                                                PDU SESSION RULES - Session 0x1                                                                                │
  ├────────┬───────┬───────┬───────┬───────┬───────┬────────────┬───────────┬─────────────────┬────────────┬────────────┬───────┬────────────────────────────────┬────────────────────────────────┤
  │  PDR   │  FAR  │  QER  │  URR  │  BAR  │  MAR  │ Precedence │ Direction │    UE IPv4      │   Action   │  Dest If   │  QFI  │       Create Outer Hdr         │       Remove Outer Hdr         │
  ├────────┼───────┼───────┼───────┼───────┼───────┼────────────┼───────────┼─────────────────┼────────────┼────────────┼───────┼────────────────────────────────┼────────────────────────────────┤
  │ 1      │ 1     │ -     │ -     │ -     │ -     │ 4294967295 │ UL        │ 12.2.1.130      │ FORW       │ CORE       │ -     │ GTP → 192.168.73.139:0x1       │ GTP TEID:0x1                   │
  │ 2      │ 2     │ -     │ -     │ -     │ -     │ 4294967295 │ DL        │ 12.2.1.130      │ FORW       │ ACCESS     │ -     │ GTP → 192.168.71.140:0x6e81da4a │ GTP TEID:0x2                   │
  └────────┴───────┴───────┴───────┴───────┴───────┴────────────┴───────────┴─────────────────┴────────────┴────────────┴───────┴────────────────────────────────┴────────────────────────────────┘
```
<!-- /excerpt -->

**Home UPF (H-UPF): uplink packets go to the Internet**, downlink packets over N9 to the V-UPF

<!-- excerpt:hupf -->
```console
  │                                                                                PDU SESSION RULES - Session 0x1                                                                                │
  ├────────┬───────┬───────┬───────┬───────┬───────┬────────────┬───────────┬─────────────────┬────────────┬────────────┬───────┬────────────────────────────────┬────────────────────────────────┤
  │  PDR   │  FAR  │  QER  │  URR  │  BAR  │  MAR  │ Precedence │ Direction │    UE IPv4      │   Action   │  Dest If   │  QFI  │       Create Outer Hdr         │       Remove Outer Hdr         │
  ├────────┼───────┼───────┼───────┼───────┼───────┼────────────┼───────────┼─────────────────┼────────────┼────────────┼───────┼────────────────────────────────┼────────────────────────────────┤
  │ 1      │ 1     │ -     │ -     │ -     │ -     │ 4294967295 │ UL        │ 12.2.1.130      │ FORW       │ CORE       │ -     │ -                              │ GTP TEID:0x1                   │
  │ 2      │ 2     │ -     │ -     │ -     │ -     │ 4294967295 │ DL        │ 12.2.1.130      │ FORW       │ ACCESS     │ -     │ GTP → 192.168.71.139:0x2       │ -                              │
  └────────┴───────┴───────┴───────┴───────┴───────┴────────────┴───────────┴─────────────────┴────────────┴────────────┴───────┴────────────────────────────────┴────────────────────────────────┘
```
<!-- /excerpt -->

### 8.3 Local-Breakout Session

**Home SMF: the home-routed session is released over N16** when the APN changes

<!-- excerpt:hsmf-rel -->
```console
[2026-12-29 10:27:40.878] [smf_api] [info] Received a PDU session release request from a V-SMF.
[2026-12-29 10:27:40.878] [smf_app] [info] Handle Nsmf_PDUSession_Release from V-SMF, PDU session 974241685
[2026-12-29 10:27:40.878] [smf_app] [info] Resources associated with this PDU Session have been released
```
<!-- /excerpt -->

**Visited AMF: the home subscription allows local breakout for `oai-lbo`**

<!-- excerpt:amf-lbo -->
```console
[2026-12-29 10:27:44.222] [amf_sbi] [info] Home subscription permits LBO for DNN oai-lbo, slice 1-ffffff
```
<!-- /excerpt -->

**Visited UPF: uplink packets go directly to the Internet**, without a tunnel to the home network

<!-- excerpt:vupf-lbo -->
```console
  │                                                                                PDU SESSION RULES - Session 0x2                                                                                │
  ├────────┬───────┬───────┬───────┬───────┬───────┬────────────┬───────────┬─────────────────┬────────────┬────────────┬───────┬────────────────────────────────┬────────────────────────────────┤
  │  PDR   │  FAR  │  QER  │  URR  │  BAR  │  MAR  │ Precedence │ Direction │    UE IPv4      │   Action   │  Dest If   │  QFI  │       Create Outer Hdr         │       Remove Outer Hdr         │
  ├────────┼───────┼───────┼───────┼───────┼───────┼────────────┼───────────┼─────────────────┼────────────┼────────────┼───────┼────────────────────────────────┼────────────────────────────────┤
  │ 1      │ 1     │ -     │ -     │ -     │ -     │ 4294967295 │ UL        │ 12.1.1.2        │ FORW       │ CORE       │ -     │ -                              │ GTP TEID:0x3                   │
  │ 2      │ 2     │ -     │ -     │ -     │ -     │ 4294967295 │ DL        │ 12.1.1.2        │ FORW       │ ACCESS     │ -     │ GTP → 192.168.71.140:0x717154ae │ -                              │
  └────────┴───────┴───────┴───────┴───────┴───────┴────────────┴───────────┴─────────────────┴────────────┴────────────┴───────┴────────────────────────────────┴────────────────────────────────┘
```
<!-- /excerpt -->

### 8.4 Packet Capture

One ping of each session. In the home-routed case, each packet appears in two GTP-U tunnels: N3 (`192.168.71.140` ↔ `192.168.71.139`) and N9 (`192.168.71.139` ↔ `192.168.73.139`). In the local-breakout case, only N3 is used:

``` shell
docker-compose-host $: tshark -r ../docs/results/roaming/cots/cots-roaming.pcap -Y 'gtp && icmp' -T fields -e frame.number -e ip.src -e ip.dst -e gtp.teid -e _ws.col.Info
```

<!-- excerpt:pcap -->
```console
1530  192.168.71.140,12.2.1.130  192.168.71.139,8.8.8.8  0x00000001  Echo (ping) request  id=0x0016, seq=1/256, ttl=64
1531  192.168.71.139,12.2.1.130  192.168.73.139,8.8.8.8  0x00000001  Echo (ping) request  id=0x0016, seq=1/256, ttl=64
1534  192.168.73.139,8.8.8.8  192.168.71.139,12.2.1.130  0x00000002  Echo (ping) reply    id=0x0016, seq=1/256, ttl=115 (request in 1531)
1535  192.168.71.139,8.8.8.8  192.168.71.140,12.2.1.130  0x6e81da4a  Echo (ping) reply    id=0x0016, seq=1/256, ttl=115
2471  192.168.71.140,12.1.1.2  192.168.71.139,8.8.8.8  0x00000003  Echo (ping) request  id=0x0019, seq=1/256, ttl=64
2474  192.168.71.139,8.8.8.8  192.168.71.140,12.1.1.2  0x717154ae  Echo (ping) reply    id=0x0019, seq=1/256, ttl=115 (request in 2471)
```
<!-- /excerpt -->

The complete logs and the capture of this run:

| Network function | Visited PLMN 999/20 | Home PLMN 999/70 |
| ---------------- | ------------------- | ---------------- |
| AMF | [amf-visited.log](./results/roaming/cots/amf-visited.log) | [amf-home.log](./results/roaming/cots/amf-home.log) |
| SMF | [smf-visited.log](./results/roaming/cots/smf-visited.log) | [smf-home.log](./results/roaming/cots/smf-home.log) |
| UPF | [upf-visited.log](./results/roaming/cots/upf-visited.log) | [upf-home.log](./results/roaming/cots/upf-home.log) |
| SEPP | [sepp-visited.log](./results/roaming/cots/sepp-visited.log) | [sepp-home.log](./results/roaming/cots/sepp-home.log) |
| NRF | [nrf-visited.log](./results/roaming/cots/nrf-visited.log) | [nrf-home.log](./results/roaming/cots/nrf-home.log) |
| AUSF | [ausf-visited.log](./results/roaming/cots/ausf-visited.log) | [ausf-home.log](./results/roaming/cots/ausf-home.log) |
| UDM | [udm-visited.log](./results/roaming/cots/udm-visited.log) | [udm-home.log](./results/roaming/cots/udm-home.log) |
| UDR | [udr-visited.log](./results/roaming/cots/udr-visited.log) | [udr-home.log](./results/roaming/cots/udr-home.log) |

Other files: [gnb.log](./results/roaming/cots/gnb.log), [cots-roaming.pcap](./results/roaming/cots/cots-roaming.pcap)

## 9. Cleanup

Select the previous APN on the phone, then remove both networks and their databases:

``` shell
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-cots-roaming.yaml down -t 3 -v
docker-compose-host $: rm -rf /tmp/oai/cots-roaming
```
