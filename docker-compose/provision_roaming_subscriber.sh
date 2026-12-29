#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Add or replace one SIM card in the home PLMN database of the COTS UE roaming scenario.
# Usage: IMSI=<imsi> KI=<ki> OPC=<opc> ./provision_roaming_subscriber.sh
# In the visited PLMN, DNN HR_DNN is home-routed and DNN LBO_DNN uses local breakout
# (lboRoamingAllowed, 3GPP TS 29.503). SD FFFFFF means "no SD": the AMF and the
# SMF look up the subscription of a slice without SD in this form. The keys are sent to MySQL through stdin.
set -euo pipefail
: "${IMSI:?}" "${KI:?}" "${OPC:?}"
HOME_PLMN="${HOME_PLMN:-99970}"; VISITED_PLMN="${VISITED_PLMN:-99920}"; HR_DNN="${HR_DNN:-oai-hr}"; LBO_DNN="${LBO_DNN:-oai-lbo}"
[[ $IMSI =~ ^[0-9]{15}$ && $KI =~ ^[0-9A-Fa-f]{32}$ && $OPC =~ ^[0-9A-Fa-f]{32}$ ]] || { echo 'IMSI must have 15 digits, KI and OPC 32 hex digits' >&2; exit 2; }
QOS='{"pduSessionTypes": {"defaultSessionType": "IPV4"}, "sscModes": {"defaultSscMode": "SSC_MODE_1"}, "5gQosProfile": {"5qi": 9, "arp": {"priorityLevel": 1, "preemptCap": "NOT_PREEMPT", "preemptVuln": "NOT_PREEMPTABLE"}, "priorityLevel": 1}, "sessionAmbr": {"uplink": "200Mbps", "downlink": "400Mbps"}}'
DNNS="[{\"dnn\": \"$HR_DNN\", \"defaultDnnIndicator\": true, \"lboRoamingAllowed\": false}, {\"dnn\": \"$LBO_DNN\", \"lboRoamingAllowed\": true}]"
{
cat <<SQL
REPLACE INTO AuthenticationSubscription
  (ueid, authenticationMethod, encPermanentKey, protectionParameterId, sequenceNumber,
   authenticationManagementField, algorithmId, encOpcKey, supi)
VALUES ('$IMSI', '5G_AKA', '$KI', '$KI',
  '{"sqn": "000000000020", "sqnScheme": "NON_TIME_BASED", "lastIndexes": {"ausf": 0}}',
  '8000', 'milenage', '$OPC', '$IMSI');
SQL
for plmn in "$HOME_PLMN" "$VISITED_PLMN"; do cat <<SQL
REPLACE INTO AccessAndMobilitySubscriptionData (ueid, servingPlmnid, nssai)
VALUES ('$IMSI', '$plmn', '{"defaultSingleNssais": [{"sst": 1}]}');
REPLACE INTO SmfSelectionSubscriptionData (ueid, servingPlmnid, subscribedSnssaiInfos)
VALUES ('$IMSI', '$plmn', '{"1": {"dnnInfos": $DNNS}, "1-ffffff": {"dnnInfos": $DNNS}}');
REPLACE INTO SessionManagementSubscriptionData (ueid, servingPlmnid, singleNssai, dnnConfigurations)
VALUES ('$IMSI', '$plmn', '{"sst": 1, "sd": "FFFFFF"}', '{"$HR_DNN": $QOS, "$LBO_DNN": $QOS}');
SQL
done
echo "SELECT ueid AS imsi, servingPlmnid AS serving_plmn, subscribedSnssaiInfos AS smf_selection FROM SmfSelectionSubscriptionData WHERE ueid = '$IMSI';"
} | docker exec -i -e MYSQL_PWD=test mysql-home mysql -utest oai_db
