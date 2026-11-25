# SPDX-License-Identifier: MIT
# ---------------------------------------------------------------------

*** Settings ***
Library    CNTestLib.py
Library    ocudu.py
Resource   common.robot

Variables    vars.py

Suite Setup       ocudu Suite Setup
Suite Teardown    ocudu Suite Teardown

*** Test Cases ***
Attach And Ping Through ocudu gNB
    [Documentation]    Attach one OAI NR UE to an ocudu gNB over ZMQ and ping the ext-DN.
    [Tags]    OCUDU    AMF    SMF    UPF    NRF    AUSF    UDM    UDR
    ${ue_ip} =    Wait Until Keyword Succeeds
    ...    90s    2s    Get ocudu UE IP Address
    Should Match Regexp    ${ue_ip}    ^12\\.1\\.1\\.[0-9]+$
    Ping From ocudu UE    ${EXT_DN1_IP}

*** Keywords ***
ocudu Suite Setup
    @{containers} =    Create List
    ...    oai-amf    oai-smf    oai-udm    oai-nrf    oai-udr
    ...    oai-ausf    mysql    oai-ext-dn    oai-upf
    Prepare Scenario    ${containers}    nrf-cn-ocudu
    Start Trace    core_network
    Start CN
    Check Core Network Health Status

    Prepare ocudu RAN
    Start ocudu gNB
    Wait Until Keyword Succeeds    60s    2s    Check ocudu gNB Health Status
    Start ocudu NR UE
    Wait Until Keyword Succeeds    60s    2s    Check ocudu RAN Health Status

ocudu Suite Teardown
    Stop ocudu RAN
    Collect All ocudu Logs
    ${docu} =    Create ocudu Docu
    Set Suite Documentation    ${docu}    append=${TRUE}
    Down ocudu RAN
    Suite Teardown Default
