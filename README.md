# SHUNT: Automated Incident Containment with User Continuity

> _In medicine, a shunt redirects fluid flow from a damaged pathway to a healthy one.  
> SHUNT redirects legitimate users from a compromised machine to a clean one while isolating the threat._

## Overview

SHUNT is an automated incident containment system that detects a network compromise, isolates the compromised node, rotates credentials across the network, and redirects the legitimate user to a clean replacement machine — all without human intervention.

The system operates as a single automated loop:

| Phase | Action       | Description                                                                         |
| ----- | ------------ | ----------------------------------------------------------------------------------- |
| 1     | **Detect**   | Monitor systems for brute force attacks. Trigger at 15+ failed logins in 5 minutes. |
| 2     | **Isolate**  | Remove public IP and move compromised VM to quarantine subnet. All traffic denied.  |
| 3     | **Rotate**   | Generate new passwords for all machines. Invalidate captured credentials.           |
| 4     | **Redirect** | Notify legitimate user with clean VM connection details and new credentials.        |

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    LabVNet (10.0.0.0/16)                    │
│                                                             │
│  ┌─────────────────┐  ┌─────────────────┐                  │
│  │ ProductionSubnet │  │ HoneypotSubnet  │                  │
│  │  10.0.1.0/24     │  │  10.0.2.0/24    │                  │
│  │                  │  │                  │                  │
│  │  VM1 (Compromised)│  │  VM3 (Honeypot) │                  │
│  │  VM2 (Clean)     │  │                  │                  │
│  └─────────────────┘  └─────────────────┘                  │
│                                                             │
│  ┌─────────────────┐                                       │
│  │ QuarantineSubnet │  ← VM1 moved here during isolation   │
│  │  10.0.3.0/24     │                                       │
│  │  DENY ALL TRAFFIC │                                       │
│  └─────────────────┘                                       │
└─────────────────────────────────────────────────────────────┘

┌─────────────────┐
│  AttackerResources│  (West US — Separate VNet)
│  KaliVM          │  → Simulates external attacker
└─────────────────┘
```

## SHUNT Response Chain

```
Attack → Event ID 4625 → Azure Monitor Agent → Log Analytics
    → Sentinel Analytics Rule (15+ failures in 5 min)
        → Sentinel Incident (High Severity)
            → Automation Rule
                → Logic App Playbook
                    → Azure Automation Runbook
                        → Phase 1: Isolate (NIC → QuarantineSubnet)
                        → Phase 2: Rotate (All VM credentials)
                        → Phase 3: Notify (Clean VM details + new password)
```

**Total response time: ~107-137 seconds**

## Lab Environment

| VM     | Role                       | Subnet                  | OS                  | Username  |
| ------ | -------------------------- | ----------------------- | ------------------- | --------- |
| VM1    | Compromised Node           | ProductionSubnet        | Windows Server 2022 | labadmin  |
| VM2    | Clean Node (User Redirect) | ProductionSubnet        | Windows Server 2022 | labadmin2 |
| VM3    | Honeypot                   | HoneypotSubnet          | Windows Server 2022 | labadmin3 |
| KaliVM | Attacker                   | Separate VNet (West US) | Kali Linux          | Attacker  |

## Technologies Used

- **Microsoft Azure** — VMs, VNets, NSGs, Managed Identity
- **Microsoft Sentinel** — SIEM, analytics rules, incident management
- **Azure Automation** — PowerShell runbook execution
- **Azure Logic Apps** — Sentinel playbook connecting detection to response
- **Kali Linux** — Attack simulation (Nmap, Hydra)
- **PowerShell** — Automation scripting
- **KQL** — Sentinel analytics rule queries
- **GNS3** — Supplementary network-layer isolation demonstration

## Repository Structure

```
SHUNT/
├── README.md
├── documentation/
│   └── SHUNT_Documentation.pdf
├── scripts/
│   ├── Invoke-IncidentResponse.ps1
│   └── sentinel-queries.kql
├── screenshots/
│   ├── azure-lab/
│   │   ├── before-state/
│   │   ├── attack-evidence/
│   │   ├── detection/
│   │   ├── automated-response/
│   │   ├── verification/
│   │   └── architecture/
│   └── gns3-lab/
└── attack-logs/
    ├── final_vm1_scan.txt
    ├── final_vm1_brute.txt
    ├── final_vm3_scan.txt
    └── final_vm3_brute.txt
```

## OSI Model Coverage

SHUNT protects across all 7 OSI layers:

| Layer           | Mechanism                        | Effectiveness                               |
| --------------- | -------------------------------- | ------------------------------------------- |
| L1 Physical     | Virtual NIC disconnection        | Fully effective in virtualized environments |
| L2 Data Link    | Subnet reassignment              | Prevents all L2 communication in production |
| L3 Network      | NSG deny-all + public IP removal | No IP packets in or out                     |
| L4 Transport    | Session termination              | All TCP/UDP connections broken              |
| L5 Session      | RDP/SSH sessions dropped         | Attacker loses active session               |
| L6 Presentation | Credential rotation              | Stolen passwords invalidated                |
| L7 Application  | All channels cut off             | C2, exfiltration channels terminated        |

## Limitations

- **Reactive** — responds after compromise, not before
- **Password-only rotation** — API keys, SSH keys, certificates not rotated
- **Threshold trade-off** — 15 attempts balances speed vs false positives
- **Pre-provisioned infrastructure** — clean VM must exist before incident

## Potential Improvements

- TLS inspection for encrypted exfiltration detection
- UEBA for behavioural anomaly detection
- Multi-credential rotation (SSH keys, tokens, certificates)
- Graduated isolation (outbound → lateral → user sessions)
- Immutable infrastructure (clean snapshot restoration)
- Real-time email/SMS notification

## Supplementary: GNS3 Lab

A simplified network-layer demonstration using GNS3 illustrates how firewall iptables rules enforce the same isolation principle that SHUNT implements via cloud NSG rules. Screenshots included in `/screenshots/gns3-lab/`.

## Author

Muhammad Ali H. Zoaka

Built as a cybersecurity project demonstrating automated incident response, network segmentation, and security automation using Azure cloud infrastructure.

## License

This project is for educational and portfolio purposes.
