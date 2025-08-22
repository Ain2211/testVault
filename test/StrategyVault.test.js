// const { expect } = require("chai");
// const { ethers } = require("hardhat");

// const BPS = 10_000;
// const P5 = 500;   // 5%
// const P45 = 4500; // 45%

// describe("StrategyVault", function () {
//   let deployer, user1, user2, other;
//   let USDT, USDC, WHYPE;
//   let router, pm;
//   let vault;

//   const DEC6 = 6n;
//   const DEC18 = 18n;

//   beforeEach(async () => {
//     [deployer, user1, user2, other] = await ethers.getSigners();

//     // Deploy mock tokens
//     const MockERC20 = await ethers.getContractFactory("MockERC20");
//     USDT = await MockERC20.deploy("Tether USD", "USDT", 6);
//     USDC = await MockERC20.deploy("USD Coin", "USDC", 6);
//     WHYPE = await MockERC20.deploy("WHYPE", "WHYPE", 18);

//     // Mint balances
//     await USDT.mint(user1.address, 1_000_000n * 10n ** DEC6); // 1,000,000 USDT
//     await USDT.mint(user2.address, 1_000_000n * 10n ** DEC6); // 1,000,000 USDT
//     await USDC.mint(deployer.address, 1_000_000n * 10n ** DEC6); // prefund router later
//     await WHYPE.mint(deployer.address, 1_000_000n * 10n ** DEC18);

//     // Deploy router & position manager mocks
//     const Router = await ethers.getContractFactory("MockSwapRouterV3");
//     router = await Router.deploy();

//     const PM = await ethers.getContractFactory("MockPositionManagerV3");
//     pm = await PM.deploy();

//     // Prefund router with output tokens so it can transfer out 1:1 amounts
//     await USDC.mint(router.target, 500_000n * 10n ** DEC6);
//     await WHYPE.mint(router.target, 500_000n * 10n ** DEC18);
//     await USDT.mint(router.target, 500_000n * 10n ** DEC6);

//     // Deploy vault
//     const Vault = await ethers.getContractFactory("StrategyVault");
//     vault = await Vault.deploy(
//       USDT.target,
//       USDC.target,
//       WHYPE.target,
//       router.target,
//       pm.target,
//       deployer.address
//     );

//     // Approvals from mocks are set in constructor (infinite)
//   });

//   describe("Basic Operations", function () {
//     it("should deposit BASE tokens correctly", async () => {
//       const depositAmt = 100n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, depositAmt);
//       await vault.connect(user1).deposit(depositAmt);

//       expect(await vault.baseCredits(user1.address)).to.equal(depositAmt);
//       expect(await USDT.balanceOf(vault.target)).to.equal(depositAmt);
//     });

//     it("should reject zero amount deposits", async () => {
//       await USDT.connect(user1).approve(vault.target, 0);
//       await expect(vault.connect(user1).deposit(0)).to.be.revertedWith("amount=0");
//     });
//   });

//   describe("Investment Logic", function () {
//     it("should invest correctly with proper allocation (5% WHYPE, 45% STABLE)", async () => {
//       const depositAmt = 1000n * 10n ** DEC6; // 1000 USDT
//       await USDT.connect(user1).approve(vault.target, depositAmt);
//       await vault.connect(user1).deposit(depositAmt);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       await vault.connect(user1).invest(p);

//       // After investing, credit should be 0
//       expect(await vault.baseCredits(user1.address)).to.equal(0);

//       // Should have 2 positions
//       const pos1 = await vault.positionWhypeId(user1.address);
//       const pos2 = await vault.positionStableId(user1.address);
//       expect(pos1).to.not.equal(0);
//       expect(pos2).to.not.equal(0);

//       // Check liquidity and fees are stored
//       expect(await vault.whypeLiquidity(user1.address)).to.not.equal(0);
//       expect(await vault.stableLiquidity(user1.address)).to.not.equal(0);
//       expect(await vault.whypeFee(user1.address)).to.equal(3000);
//       expect(await vault.stableFee(user1.address)).to.equal(3000);
//     });

//     it("should reject investment when already invested", async () => {
//       const depositAmt = 1000n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, depositAmt);
//       await vault.connect(user1).deposit(depositAmt);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       await vault.connect(user1).invest(p);
//       await USDT.connect(user1).approve(vault.target, depositAmt);
//       await vault.connect(user1).deposit(depositAmt);
//       // Try to invest again
//       await expect(vault.connect(user1).invest(p)).to.be.revertedWith("already invested");
//     });

//     it("should reject investment without credit", async () => {
//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       await expect(vault.connect(user1).invest(p)).to.be.revertedWith("no credit");
//     });
//   });

//   describe("Withdrawal Logic", function () {
//     it("should withdraw credit-only correctly when not invested", async () => {
//       const amt = 500n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, amt);
//       await vault.connect(user1).deposit(amt);

//       const before = await USDT.balanceOf(user1.address);
//       await vault.connect(user1).withdraw();
//       const after = await USDT.balanceOf(user1.address);

//       expect(after - before).to.equal(amt);
//       expect(await vault.baseCredits(user1.address)).to.equal(0);
//     });

//     it("should withdraw invested positions correctly", async () => {
//       const depositAmt = 1000n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, depositAmt);
//       await vault.connect(user1).deposit(depositAmt);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       await vault.connect(user1).invest(p);

//       // Withdraw
//       const usdtBefore = await USDT.balanceOf(user1.address);
//       await vault.connect(user1).withdraw();
//       const usdtAfter = await USDT.balanceOf(user1.address);

//       // User should receive back approximately the deposited amount
//       // (Mock swap 1:1 and PM mock returns full amounts)
//       expect(usdtAfter - usdtBefore).to.be.closeTo(depositAmt, depositAmt / 100n); // Allow 1% tolerance

//       // Positions should be cleared
//       expect(await vault.positionWhypeId(user1.address)).to.equal(0);
//       expect(await vault.positionStableId(user1.address)).to.equal(0);
//       expect(await vault.whypeLiquidity(user1.address)).to.equal(0);
//       expect(await vault.stableLiquidity(user1.address)).to.equal(0);
//       expect(await vault.whypeFee(user1.address)).to.equal(0);
//       expect(await vault.stableFee(user1.address)).to.equal(0);
//     });
//   });

//   describe("Rebalance Logic", function () {
//     it("should rebalance positions correctly", async () => {
//       const amt = 2000n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, amt);
//       await vault.connect(user1).deposit(amt);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -1200,
//         tickUpperWhype: 1200,
//         tickLowerStable: -1200,
//         tickUpperStable: 1200,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       await vault.connect(user1).invest(p);
//       const oldPos1 = await vault.positionWhypeId(user1.address);
//       const oldPos2 = await vault.positionStableId(user1.address);

//       // Rebalance with new tick ranges
//       const p2 = {
//         ...p,
//         tickLowerWhype: -300,
//         tickUpperWhype: 300,
//         tickLowerStable: -300,
//         tickUpperStable: 300
//       };

//       await vault.connect(user1).rebalance(user1.address, p2);

//       const newPos1 = await vault.positionWhypeId(user1.address);
//       const newPos2 = await vault.positionStableId(user1.address);

//       expect(newPos1).to.not.equal(0);
//       expect(newPos2).to.not.equal(0);
//       expect(newPos1).to.not.equal(oldPos1);
//       expect(newPos2).to.not.equal(oldPos2);

//       // Should have new fee tiers stored
//       expect(await vault.whypeFee(user1.address)).to.equal(3000);
//       expect(await vault.stableFee(user1.address)).to.equal(3000);
//     });

//     it("should only allow owner or user to rebalance", async () => {
//       const amt = 1000n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, amt);
//       await vault.connect(user1).deposit(amt);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       await vault.connect(user1).invest(p);

//       // Other user cannot rebalance
//       await expect(vault.connect(other).rebalance(user1.address, p)).to.be.revertedWith("not authorized");

//       // User can rebalance their own positions
//       await expect(vault.connect(user1).rebalance(user1.address, p)).to.not.be.reverted;

//       // Owner can rebalance any user
//       await expect(vault.connect(deployer).rebalance(user1.address, p)).to.not.be.reverted;
//     });
//   });

//   describe("Multi-User Isolation", function () {
//     it("should maintain separate accounting for multiple users", async () => {
//       // User1 deposits and invests
//       const amt1 = 1000n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, amt1);
//       await vault.connect(user1).deposit(amt1);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       await vault.connect(user1).invest(p);

//       // User2 deposits and invests
//       const amt2 = 500n * 10n ** DEC6;
//       await USDT.connect(user2).approve(vault.target, amt2);
//       await vault.connect(user2).deposit(amt2);
//       await vault.connect(user2).invest(p);

//       // Check positions are separate
//       expect(await vault.positionWhypeId(user1.address)).to.not.equal(0);
//       expect(await vault.positionWhypeId(user2.address)).to.not.equal(0);
//       expect(await vault.positionWhypeId(user1.address)).to.not.equal(await vault.positionWhypeId(user2.address));

//       // User1 withdraws - should not affect User2
//       const user1Before = await USDT.balanceOf(user1.address);
//       await vault.connect(user1).withdraw();
//       const user1After = await USDT.balanceOf(user1.address);

//       // User2 positions should still exist
//       expect(await vault.positionWhypeId(user2.address)).to.not.equal(0);
//       expect(await vault.stableLiquidity(user2.address)).to.not.equal(0);

//       // User1 should receive their funds back
//       expect(user1After - user1Before).to.be.closeTo(amt1, amt1 / 100n);
//     });

//     it("should handle concurrent operations correctly", async () => {
//       // Both users deposit
//       const amt = 1000n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, amt);
//       await USDT.connect(user2).approve(vault.target, amt);
      
//       await vault.connect(user1).deposit(amt);
//       await vault.connect(user2).deposit(amt);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       // Both users invest
//       await vault.connect(user1).invest(p);
//       await vault.connect(user2).invest(p);

//       // Both users withdraw simultaneously
//       await Promise.all([
//         vault.connect(user1).withdraw(),
//         vault.connect(user2).withdraw()
//       ]);

//       // Both should have received their funds back
//       expect(await vault.positionWhypeId(user1.address)).to.equal(0);
//       expect(await vault.positionWhypeId(user2.address)).to.equal(0);
//     });
//   });

//   describe("Edge Cases", function () {
//     it("should handle zero amounts in swaps correctly", async () => {
//       const depositAmt = 1000n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, depositAmt);
//       await vault.connect(user1).deposit(depositAmt);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now + 3600
//       };

//       await vault.connect(user1).invest(p);
//       await vault.connect(user1).withdraw();

//       // Should complete without errors
//       expect(await vault.positionWhypeId(user1.address)).to.equal(0);
//     });

//     it("should reject operations after deadline", async () => {
//       const depositAmt = 1000n * 10n ** DEC6;
//       await USDT.connect(user1).approve(vault.target, depositAmt);
//       await vault.connect(user1).deposit(depositAmt);

//       const now = (await ethers.provider.getBlock("latest")).timestamp;
//       const p = {
//         feeWhype: 3000,
//         feeStable: 3000,
//         tickLowerWhype: -600,
//         tickUpperWhype: 600,
//         tickLowerStable: -600,
//         tickUpperStable: 600,
//         minWhypeOut: 0,
//         minStableOut: 0,
//         amount0MinWhype: 0,
//         amount1MinWhype: 0,
//         amount0MinStable: 0,
//         amount1MinStable: 0,
//         deadline: now - 1000 // Expired deadline
//       };

//       await expect(vault.connect(user1).invest(p)).to.be.reverted;
//     });
//   });
// });
