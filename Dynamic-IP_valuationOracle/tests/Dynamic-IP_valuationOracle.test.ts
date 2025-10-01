import { describe, it, expect, beforeEach } from 'vitest';
import { Clarinet, Tx, Chain, Account, types } from '@hirosystems/clarinet-sdk';

describe('Dynamic IP Valuation Oracle Tests', () => {
  let deployer: Account;
  let oracle1: Account;
  let oracle2: Account;
  let ipOwner: Account;

  beforeEach(async () => {
    // Accounts will be initialized by Clarinet
  });

  it('should register a new IP asset successfully', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    deployer = accounts.get('deployer')!;
    ipOwner = accounts.get('wallet_1')!;

    const block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-ip-asset',
        [
          types.ascii('Patent-AI-Algorithm'),
          types.ascii('Patent'),
          types.uint(1000000)
        ],
        ipOwner.address
      )
    ]);

    block.receipts[0].result.expectOk().expectUint(1);
    expect(block.receipts[0].result).toContain('(ok u1)');
  });

  it('should register an oracle with sufficient stake', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    oracle1 = accounts.get('wallet_2')!;

    const block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-oracle',
        [
          types.ascii('TechValuations-Oracle'),
          types.uint(1000000)
        ],
        oracle1.address
      )
    ]);

    block.receipts[0].result.expectOk().expectUint(1);
  });

  it('should fail to register oracle with insufficient stake', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    oracle1 = accounts.get('wallet_2')!;

    const block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-oracle',
        [
          types.ascii('LowStake-Oracle'),
          types.uint(500000) // Less than minimum
        ],
        oracle1.address
      )
    ]);

    block.receipts[0].result.expectErr().expectUint(105); // err-insufficient-stake
  });

  it('should submit valuation and update IP value', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    ipOwner = accounts.get('wallet_1')!;
    oracle1 = accounts.get('wallet_2')!;

    // First register IP
    let block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-ip-asset',
        [
          types.ascii('Trademark-BrandX'),
          types.ascii('Trademark'),
          types.uint(500000)
        ],
        ipOwner.address
      )
    ]);

    // Register oracle
    block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-oracle',
        [
          types.ascii('BrandValuation-Oracle'),
          types.uint(1000000)
        ],
        oracle1.address
      )
    ]);

    // Submit valuation
    block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'submit-valuation',
        [
          types.uint(1), // ip-id
          types.uint(750000), // value
          types.uint(85), // confidence-score
          types.uint(110), // market-factor
          types.uint(95), // utility-score
          types.ascii('Strong brand recognition in target market')
        ],
        oracle1.address
      )
    ]);

    block.receipts[0].result.expectOk().expectUint(1); // valuation-id
  });

  it('should retrieve IP asset details', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    ipOwner = accounts.get('wallet_1')!;

    // Register IP
    let block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-ip-asset',
        [
          types.ascii('Copyright-Novel'),
          types.ascii('Copyright'),
          types.uint(250000)
        ],
        ipOwner.address
      )
    ]);

    // Query IP asset
    const ipAsset = chain.callReadOnlyFn(
      'Dynamic-IP_valuationOracle',
      'get-ip-asset',
      [types.uint(1)],
      deployer.address
    );

    expect(ipAsset.result).toContain('owner');
    expect(ipAsset.result).toContain('Copyright-Novel');
  });

  it('should calculate weighted valuation correctly', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    deployer = accounts.get('deployer')!;

    const calculation = chain.callReadOnlyFn(
      'Dynamic-IP_valuationOracle',
      'calculate-weighted-valuation',
      [
        types.uint(1000000), // base-value
        types.uint(120), // market-factor (120%)
        types.uint(90) // utility-score (90%)
      ],
      deployer.address
    );

    calculation.result.expectOk();
    // Expected: (1000000 * 120 / 100 + 1000000 * 90 / 100) / 2 = 1050000
    expect(calculation.result).toContain('1050000');
  });

  it('should track oracle reputation after valuation', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    ipOwner = accounts.get('wallet_1')!;
    oracle1 = accounts.get('wallet_2')!;

    // Register IP and Oracle
    let block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-ip-asset',
        [types.ascii('Software-License'), types.ascii('License'), types.uint(300000)],
        ipOwner.address
      ),
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-oracle',
        [types.ascii('Software-Oracle'), types.uint(1000000)],
        oracle1.address
      )
    ]);

    // Submit valuation
    block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'submit-valuation',
        [
          types.uint(1),
          types.uint(400000),
          types.uint(90),
          types.uint(105),
          types.uint(100),
          types.ascii('Solid licensing potential')
        ],
        oracle1.address
      )
    ]);

    // Check oracle reputation increased
    const oracleData = chain.callReadOnlyFn(
      'Dynamic-IP_valuationOracle',
      'get-oracle',
      [types.principal(oracle1.address)],
      oracle1.address
    );

    expect(oracleData.result).toContain('reputation-score');
    expect(oracleData.result).toContain('u101'); // Initial 100 + 1
  });

  it('should deactivate IP asset by owner', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    ipOwner = accounts.get('wallet_1')!;

    // Register IP
    let block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-ip-asset',
        [types.ascii('Design-Patent'), types.ascii('Design'), types.uint(150000)],
        ipOwner.address
      )
    ]);

    // Deactivate IP
    block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'deactivate-ip-asset',
        [types.uint(1)],
        ipOwner.address
      )
    ]);

    block.receipts[0].result.expectOk().expectBool(true);
  });

  it('should prevent non-oracle from submitting valuation', () => {
    const chain = new Chain();
    const accounts = chain.getAccounts();
    ipOwner = accounts.get('wallet_1')!;
    const nonOracle = accounts.get('wallet_3')!;

    // Register IP only
    let block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'register-ip-asset',
        [types.ascii('Trade-Secret'), types.ascii('Trade Secret'), types.uint(800000)],
        ipOwner.address
      )
    ]);

    // Try to submit valuation without being registered oracle
    block = chain.mineBlock([
      Tx.contractCall(
        'Dynamic-IP_valuationOracle',
        'submit-valuation',
        [
          types.uint(1),
          types.uint(900000),
          types.uint(80),
          types.uint(100),
          types.uint(95),
          types.ascii('Unauthorized valuation attempt')
        ],
        nonOracle.address
      )
    ]);

    block.receipts[0].result.expectErr().expectUint(104); // err-oracle-not-found
  });
});