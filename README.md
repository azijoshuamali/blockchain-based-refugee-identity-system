# blockchain-based-refugee-identity-system

A blockchain-based identity registry for displaced persons, enabling self-sovereign identity issuance, attestations, and revocation logs. Built with Clarity and Clarinet.

## Overview
This project models a minimal on-chain identity credentialing system for refugees. It supports: 
- Registrar-admin onboarding of refugee DIDs (decentralized identifiers) 
- Attestations issued by approved verifiers 
- Revocation and status tracking 
- Query functions for individuals and NGOs 

The contracts are intentionally simple and self-contained: no cross-contract calls or trait usage.

## Tech Stack
- Clarity (Stacks smart contracts)
- Clarinet for local development and testing

## Getting Started
- Install Clarinet: https://docs.hiro.so/clarinet/
- Check contracts: 
```
clarinet check
```

## Project Structure
- contracts/ — Clarity contracts
- tests/ — Test scaffolding (TypeScript)
- Clarinet.toml — Project configuration
- settings/ — Network config

## License
MIT
