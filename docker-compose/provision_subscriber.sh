#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Add or update one SIM card in the OAI subscriber database of the LibreSDR tutorial.
# Usage: IMSI=<15 digits> KI=<32 hex> OPC=<32 hex> ./provision_subscriber.sh
# The keys are sent to MySQL on standard input: they are never written to a file.
set -euo pipefail
: "${IMSI:?set IMSI}" "${KI:?set KI}" "${OPC:?set OPC}"
[[ $IMSI =~ ^[0-9]{15}$ ]] || { echo "IMSI must have 15 digits" >&2; exit 1; }
[[ $KI =~ ^[0-9A-Fa-f]{32}$ && $OPC =~ ^[0-9A-Fa-f]{32}$ ]] || { echo "KI and OPC must have 32 hex digits" >&2; exit 1; }
PLMN=${PLMN:-99970}; DNN=${DNN:-internet}
docker exec -i -e MYSQL_PWD=test mysql mysql -utest oai_db <<SQL
REPLACE INTO AuthenticationSubscription
  (ueid, authenticationMethod, encPermanentKey, protectionParameterId, sequenceNumber,
   authenticationManagementField, algorithmId, encOpcKey, supi)
VALUES ('$IMSI', '5G_AKA', '$KI', '$KI',
  '{"sqn": "000000000020", "sqnScheme": "NON_TIME_BASED", "lastIndexes": {"ausf": 0}}',
  '8000', 'milenage', '$OPC', '$IMSI');
REPLACE INTO AccessAndMobilitySubscriptionData (ueid, servingPlmnid, nssai)
VALUES ('$IMSI', '$PLMN', '{"defaultSingleNssais": [{"sst": 1}]}');
REPLACE INTO SessionManagementSubscriptionData (ueid, servingPlmnid, singleNssai, dnnConfigurations)
VALUES ('$IMSI', '$PLMN', '{"sst": 1}',
  '{"$DNN": {"pduSessionTypes": {"defaultSessionType": "IPV4"}, "sscModes": {"defaultSscMode": "SSC_MODE_1"}, "5gQosProfile": {"5qi": 9, "arp": {"priorityLevel": 1, "preemptCap": "NOT_PREEMPT", "preemptVuln": "NOT_PREEMPTABLE"}, "priorityLevel": 1}, "sessionAmbr": {"uplink": "200Mbps", "downlink": "400Mbps"}}}');
SELECT ueid AS imsi, authenticationMethod AS method FROM AuthenticationSubscription WHERE ueid = '$IMSI';
SQL
