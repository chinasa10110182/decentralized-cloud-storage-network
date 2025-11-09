# Decentralized Cloud Storage Network

A blockchain-based distributed file storage system that enables users to leverage spare hard drive space from network participants, offering a cost-effective, private, and censorship-resistant alternative to centralized cloud storage.

## Overview

This decentralized cloud storage network provides a peer-to-peer file storage solution that is:

- **10x Cheaper**: Significantly reduced costs compared to traditional centralized cloud providers
- **Privacy-Focused**: Client-side encryption ensures data privacy from storage providers
- **Censorship-Resistant**: Distributed architecture prevents single points of failure or control
- **Incentivized**: Token-based reward system for storage providers
- **Redundant**: File sharding across multiple nodes ensures data availability

## Key Features

### Storage Provisioning & Payment
- Rent unused hard drive space and earn tokens
- Automatic payment distribution based on storage provided and uptime
- File sharding with redundancy across multiple nodes
- Client-side encryption for enhanced privacy
- Performance monitoring and reputation scoring

### Data Retrieval & Incentive Mechanism
- Optimized file retrieval with content caching
- Premium rewards for fast and reliable providers
- Automatic data migration for offline nodes
- Tiered storage options (hot to cold archival)
- Stake slashing for unreliable providers

## Smart Contracts

This project includes two core smart contracts:

1. **storage-provisioning-and-payment**: Manages storage provisioning, payments, node reputation, and data redundancy
2. **data-retrieval-and-incentive-mechanism**: Handles file retrieval optimization, provider incentives, and penalty mechanisms

## Technology Stack

- **Blockchain**: Stacks blockchain
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Vitest

## Getting Started

### Prerequisites
- Clarinet installed
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/chinasa10110182/decentralized-cloud-storage-network.git

# Navigate to project directory
cd decentralized-cloud-storage-network

# Install dependencies
npm install

# Run tests
npm test
```

### Development

```bash
# Check contract syntax
clarinet check

# Run Clarinet console
clarinet console

# Deploy to devnet
clarinet integrate
```

## Architecture

The system operates through a dual-contract architecture:

1. Storage providers register their available storage capacity
2. Users upload encrypted and sharded files to multiple nodes
3. Smart contracts manage payments based on uptime and storage proof
4. Retrieval requests are optimized through caching and node selection
5. Reputation system ensures network reliability

## Token Economics

- **Storage Providers**: Earn tokens for providing storage and maintaining uptime
- **Premium Rewards**: High-performance nodes receive bonus incentives
- **Penalty Mechanism**: Unreliable providers face stake slashing
- **Tiered Pricing**: Different storage tiers with corresponding rewards

## Security

- Client-side encryption before upload
- Multi-signature verification for payments
- Proof-of-storage validation
- Reputation-based node selection
- Automated penalty enforcement

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

This project is open source and available under the MIT License.

## Contact

For questions or support, please open an issue on GitHub.

---

**Built on Stacks** | **Powered by Clarity**
