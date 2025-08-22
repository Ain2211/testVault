const { ethers } = require("hardhat");

async function main() {
  const [deployer] = await ethers.getSigners();

  console.log("Deployer:", deployer.address);

  // TODO: Replace these with real token & router addresses on your chain:
  const USDT  = "0x0000000000000000000000000000000000000001";
  const USDC  = "0x0000000000000000000000000000000000000002";
  const WHYPE = "0x0000000000000000000000000000000000000003";
  const ROUTER = "0x0000000000000000000000000000000000000004";
  const POSITION_MANAGER = "0x0000000000000000000000000000000000000005";

  const Vault = await ethers.getContractFactory("StrategyVault");
  const vault = await Vault.deploy(USDT, USDC, WHYPE, ROUTER, POSITION_MANAGER, deployer.address);
  await vault.waitForDeployment();

  console.log("StrategyVault deployed at:", await vault.getAddress());
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
