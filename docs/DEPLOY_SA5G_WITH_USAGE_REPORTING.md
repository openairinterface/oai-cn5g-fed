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
      <b><font size = "5">OpenAirInterface 5G Core Network Deployment with Usage Reporting (eBPF UPF) using Docker Compose</font></b>
    </td>
  </tr>
</table>

# Usage Reporting

With usage reporting the SMF installs a Usage Reporting Rule (URR) in the UPF for every PDU session.
The UPF measures the session's traffic and reports it to the SMF over N4, in PFCP Session Report
Requests (Report Type `USAR`) and in the responses to Session Modification and Deletion Requests
(3GPP TS 29.244 §5.2.2). The SMF is the one that turns these reports into charging data for the
CHF; the UPF only speaks PFCP.

The eBPF UPF splits the work:

- the XDP program counts bytes and packets per session and URR, and raises an event when a volume
  threshold armed by user space is reached;
- the UPF control plane evaluates the reporting triggers (periodic, volume and time thresholds,
  quotas), keeps the measurement windows and sequence numbers, and builds the PFCP reports.

This tutorial reuses the `basic-ebpf` deployment with the OAI RF simulator RAN and only changes the
configuration.

## At A Glance

| Item | Value |
| ---- | ----- |
| Goal | See the eBPF UPF send Usage Reports to the SMF over N4 |
| Working directory | `oai-cn5g-fed/docker-compose` |
| Core compose file | `docker-compose-basic-nrf-ebpf.yaml` |
| RFSIM RAN compose file | `docker-compose-oai-rfsim-ebpf.yaml` |
| Reference configuration | `conf/basic_nrf_config_ebpf.yaml` |
| N4 capture | `demo-oai` bridge, UDP port 8805 |
| Result folder used below | `/tmp/oai/usage-reporting` |

**Reading time**: ~15 minutes

**Replication time**: ~20-30 minutes, depending on image availability.

**TABLE OF CONTENTS**

[[_TOC_]]

Use the document outline or your Markdown viewer to navigate between sections.

## 1. Pre-Requisites

Follow the [deployment pre-requisites](./DEPLOY_PRE_REQUISITES.md) and make sure you can run the
[basic deployment](./DEPLOY_SA5G_BASIC_DEPLOYMENT.md) before starting here. This tutorial assumes
you are in the `oai-cn5g-fed/docker-compose` folder and that `tshark` is installed on the host.

Create the folder used for the logs and the capture of this tutorial.

<!---
For CI purposes please ignore this line
``` shell
docker-compose-host $: rm -rf /tmp/oai/usage-reporting
```
-->

``` shell
docker-compose-host $: mkdir -p /tmp/oai/usage-reporting
docker-compose-host $: chmod 777 /tmp/oai/usage-reporting
```

## 2. The Usage Reporting Rule Sent By The SMF

When `enable_usage_reporting` is on for a UPF, the OAI SMF adds this URR to every PDU session it
establishes on it:

| URR IE (TS 29.244) | Value | Effect in the UPF |
| ------------------ | ----- | ----------------- |
| Measurement Method | VOLUM, DURAT | reports carry a Volume Measurement and a Duration Measurement |
| Reporting Triggers | PERIO, VOLTH, TIMTH | |
| Measurement Period | 10 s | a report every 10 s, with or without traffic |
| Volume Threshold | DL 1000 bytes | a report as soon as 1000 downlink bytes were counted since the last report |
| Time Threshold | 5 s | a report when the current measurement window is 5 s old |

Every report closes the URR's measurement window and opens the next one, and carries a UR-SEQN that
increases by one per report.

When the session is deleted, the UPF puts the last report (trigger `TERMR`) in the PFCP Session
Deletion Response.

## 3. Enable Usage Reporting In The Configuration

Two settings in [conf/basic_nrf_config_ebpf.yaml](../docker-compose/conf/basic_nrf_config_ebpf.yaml)
have to change:

```yaml
smf:
  upfs:
    - host: oai-upf
      config:
        enable_usage_reporting: yes   # the SMF sends a URR in every session

upf:
  support_features:
    enable_bpf_datapath: yes
    enable_urr: yes                   # the UPF measures and reports
```

``` shell
docker-compose-host $: sed -i 's/enable_usage_reporting: no/enable_usage_reporting: yes/' conf/basic_nrf_config_ebpf.yaml
docker-compose-host $: grep -q 'enable_urr' conf/basic_nrf_config_ebpf.yaml || sed -i '/^    enable_bpf_datapath: yes$/a\    enable_urr: yes' conf/basic_nrf_config_ebpf.yaml
docker-compose-host $: grep -n 'enable_usage_reporting\|enable_urr\|enable_bpf_datapath:' conf/basic_nrf_config_ebpf.yaml
```

## 4. Deploy The Core Network

``` shell
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-ebpf.yaml up -d
docker-compose-host $: timeout 180 bash -c 'until [ "$(docker inspect -f "{{.State.Health.Status}}" mysql 2>/dev/null)" = "healthy" ]; do sleep 2; done'
docker-compose-host $: timeout 120 bash -c 'until [ "$(docker inspect -f "{{.State.Health.Status}}" oai-amf 2>/dev/null)" = "healthy" ]; do sleep 2; done'
docker-compose-host $: timeout 120 bash -c 'until [ "$(docker inspect -f "{{.State.Health.Status}}" oai-smf 2>/dev/null)" = "healthy" ]; do sleep 2; done'
docker-compose-host $: timeout 120 bash -c 'until [ "$(docker inspect -f "{{.State.Health.Status}}" oai-upf 2>/dev/null)" = "healthy" ]; do sleep 2; done'
docker-compose-host $: timeout 120 bash -c 'until [ "$(docker inspect -f "{{.State.Health.Status}}" oai-ext-dn 2>/dev/null)" = "healthy" ]; do sleep 2; done'
docker-compose-host $: docker logs oai-upf 2>&1 | grep -E "Enable Usage Reporting|URR Reporting|Usage reporting started"
```

<details>
<summary>The output will look like this:</summary>

``` console
[config ] [info]     + Enable Usage Reporting  (URR)............: Yes
[upf_app] [info] URR: watermark event consumer started
[upf_app] [info] Usage reporting started
[upf_app] [info]   ├─ URR Reporting     :  ✓ on
```
</details>

## 5. Capture N4

PFCP runs on UDP port 8805 between the SMF and the UPF, on the `demo-oai` bridge. Docker creates
this bridge when it deploys the core network, so start the capture now, before the RAN: the PDU
session, and with it the URR, is established in the next section.

``` shell
docker-compose-host $: nohup sudo tshark -i demo-oai -f "udp port 8805" -w /tmp/oai/usage-reporting/n4.pcap > /tmp/oai/usage-reporting/tshark.log 2>&1 &
docker-compose-host $: timeout 30 bash -c 'until [ -s /tmp/oai/usage-reporting/n4.pcap ]; do sleep 1; done'
```

## 6. Deploy The RAN

``` shell
docker-compose-host $: docker-compose -f docker-compose-oai-rfsim-ebpf.yaml up -d oai-gnb
docker-compose-host $: timeout 180 bash -c 'until docker logs oai-gnb 2>&1 | grep -qE "RU 0 (RF started|rf device ready)"; do sleep 3; done'
docker-compose-host $: docker-compose -f docker-compose-oai-rfsim-ebpf.yaml up -d oai-nr-ue1
docker-compose-host $: timeout 300 bash -c 'until docker exec oai-nr-ue1 ip -4 a show oaitun_ue1 2>/dev/null | grep -q "inet "; do sleep 3; done'
docker-compose-host $: docker exec oai-nr-ue1 ip -4 a show oaitun_ue1
```

## 7. Time-Based Reports Without Traffic

The periodic (10 s) and time-threshold (5 s) triggers run on a timer in the UPF, so they fire even
when the UE sends nothing.

``` shell
docker-compose-host $: timeout 60 bash -c 'until docker logs oai-smf 2>&1 | grep -q "Trigger         -> Time Threshold"; do sleep 2; done'
docker-compose-host $: timeout 60 bash -c 'until docker logs oai-smf 2>&1 | grep -q "Trigger         -> Periodic Reporting"; do sleep 2; done'
docker-compose-host $: docker logs oai-upf 2>&1 | grep "Usage report to CP SEID" | head -5
```

<details>
<summary>The output will look like this:</summary>

``` console
[upf_n4 ] [info] Usage report to CP SEID 0x1 URR 1 UR-SEQN 0: UL 0 B, DL 0 B
[upf_n4 ] [info] Usage report to CP SEID 0x1 URR 1 UR-SEQN 1: UL 0 B, DL 0 B
[upf_n4 ] [info] Usage report to CP SEID 0x1 URR 1 UR-SEQN 2: UL 0 B, DL 0 B
```
</details>

## 8. Volume Threshold Report

Each echo reply below carries more than 1000 bytes downlink, so the first one crosses the volume
threshold. The XDP program raises an event, and the UPF reports right away instead of waiting for
the next timer.

``` shell
docker-compose-host $: docker exec oai-nr-ue1 ping -I oaitun_ue1 -c 5 -s 1000 192.168.72.135
docker-compose-host $: timeout 30 bash -c 'until docker logs oai-smf 2>&1 | grep -q "Trigger         -> Volume Threshold"; do sleep 2; done'
docker-compose-host $: docker logs oai-smf 2>&1 | grep -B3 -A9 "Trigger         -> Volume Threshold" | head -14
```

<details>
<summary>The output will look like this:</summary>

``` console
[smf_app] [info]          SEID            -> 1
[smf_app] [info]          UR-SEQN         -> 7
[smf_app] [info]          Trigger         -> Volume Threshold
[smf_app] [info]          Duration        -> 1
[smf_app] [info]          NoP    Total    -> 2
[smf_app] [info]                 Uplink   -> 1
[smf_app] [info]                 Downlink -> 1
[smf_app] [info]          Volume Total    -> 2084
[smf_app] [info]                 Uplink   -> 1042
[smf_app] [info]                 Downlink -> 1042
```

The volumes are the sizes of the packets as the XDP program sees them.
</details>

## 9. Check The Reports On N4

``` shell
docker-compose-host $: sleep 2
docker-compose-host $: sudo cp /tmp/oai/usage-reporting/n4.pcap /tmp/oai/usage-reporting/n4-copy.pcap
docker-compose-host $: sudo chmod 644 /tmp/oai/usage-reporting/n4-copy.pcap
docker-compose-host $: test "$(tshark -r /tmp/oai/usage-reporting/n4-copy.pcap -Y 'pfcp.msg_type == 56' 2>/dev/null | wc -l)" -ge 3
docker-compose-host $: tshark -r /tmp/oai/usage-reporting/n4-copy.pcap -Y 'pfcp.msg_type == 56 || pfcp.msg_type == 57' 2>/dev/null | head -6
docker-compose-host $: tshark -r /tmp/oai/usage-reporting/n4-copy.pcap -Y 'pfcp.msg_type == 56' -V 2>/dev/null | grep -m 1 -A 30 "Usage Report"
```

Message type 56 is the PFCP Session Report Request, 57 its response from the SMF. In the detailed
view, check the Start Time and End Time: they are NTP timestamps and must decode to the current date.

<details>
<summary>The output will look like this:</summary>

``` console
  ... 192.168.70.129 → 192.168.70.133 PFCP 115 PFCP Session Report Request
  ... 192.168.70.133 → 192.168.70.129 PFCP 62 PFCP Session Report Response
...
    Usage Report : [Grouped IE]
        IE Type: Usage Report (Session Report Request) (80)
        URR ID : 1
        UR-SEQN : 0
        Usage Report Trigger : [TIMTH]
        Start Time : Dec  4, 2026 10:12:01.000000000 UTC
        End Time : Dec  4, 2026 10:12:06.000000000 UTC
        Volume Measurement : Type: 4, Length: 49
        Duration Measurement : 5
```
</details>

## 10. Final Report At Session Deletion

Stopping the UE releases its PDU session; the UPF then puts the final report (trigger `TERMR`) in
the PFCP Session Deletion Response (message type 55, Usage Report IE type 79). Whether the session
is released right away depends on the UE deregistering, so this check is informational.

``` shell
docker-compose-host $: docker-compose -f docker-compose-oai-rfsim-ebpf.yaml stop -t 5 oai-nr-ue1
docker-compose-host $: sleep 10
docker-compose-host $: sudo cp /tmp/oai/usage-reporting/n4.pcap /tmp/oai/usage-reporting/n4-copy.pcap
docker-compose-host $: sudo chmod 644 /tmp/oai/usage-reporting/n4-copy.pcap
docker-compose-host $: tshark -r /tmp/oai/usage-reporting/n4-copy.pcap -Y 'pfcp.msg_type == 55' -V 2>/dev/null | grep -A 12 "Usage Report" || true
```

## 11. Collect The Logs And Undeploy

``` shell
docker-compose-host $: sudo pkill tshark || true
docker-compose-host $: docker logs oai-amf > /tmp/oai/usage-reporting/amf.log 2>&1
docker-compose-host $: docker logs oai-smf > /tmp/oai/usage-reporting/smf.log 2>&1
docker-compose-host $: docker logs oai-upf > /tmp/oai/usage-reporting/upf.log 2>&1
docker-compose-host $: docker logs oai-nrf > /tmp/oai/usage-reporting/nrf.log 2>&1
docker-compose-host $: docker logs oai-ext-dn > /tmp/oai/usage-reporting/ext-dn.log 2>&1
docker-compose-host $: docker logs oai-gnb > /tmp/oai/usage-reporting/gnb.log 2>&1
docker-compose-host $: docker logs oai-nr-ue1 > /tmp/oai/usage-reporting/nr-ue.log 2>&1
docker-compose-host $: docker-compose -f docker-compose-oai-rfsim-ebpf.yaml down -t 2
docker-compose-host $: docker-compose -f docker-compose-basic-nrf-ebpf.yaml down -t 2
```

## 12. Restore The Default Configuration

``` shell
docker-compose-host $: sed -i 's/enable_usage_reporting: yes/enable_usage_reporting: no/' conf/basic_nrf_config_ebpf.yaml
docker-compose-host $: sed -i '/^    enable_urr: yes$/d' conf/basic_nrf_config_ebpf.yaml
```

## 13. Troubleshooting

| Symptom | First check |
| ------- | ----------- |
| No `Usage reporting started` in the UPF log | `enable_urr: yes` must be under `upf.support_features`, and `enable_bpf_datapath: yes` |
| UPF started but no report reaches the SMF | `enable_usage_reporting: yes` must be set for host `oai-upf` under `smf.upfs`, otherwise the SMF sends no URR; check for `Create URR` in the Session Establishment Request in the capture |
| Time reports but no Volume Threshold report | The volume threshold is on the downlink only: the UE must receive more than 1000 bytes within one 5 s window |
| `ring_buffer__new failed` in the UPF log | The kernel or the container lacks BPF ring buffer support (Linux 5.8 or later); time-based reports still work, volume thresholds do not |
| Start / End Time decode to 1900 or 2036 in Wireshark | The UPF image predates the NTP time fix; update it |
