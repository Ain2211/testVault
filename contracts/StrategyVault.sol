// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

// === Uniswap v3 official interfaces ===
import {ISwapRouter} from "@uniswap/v3-periphery/contracts/interfaces/ISwapRouter.sol";
import {INonfungiblePositionManager} from "./interfaces/INonfungiblePositionManager.sol";

import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

/// @title StrategyVault for Hyperswap v3 (compatible with Uniswap v3)
/// @notice Stores two LP positions (BASE/WHYPE, BASE/STABLE) per user. Fixed allocation: 5% & 45%.
contract StrategyVault is Ownable, ReentrancyGuard, IERC721Receiver {
    using SafeERC20 for IERC20;

    // ====== Token & router config ======
    IERC20 public immutable BASE; // e.g. USDT/USDC/... (underlying base token)
    IERC20 public immutable STABLE; // e.g. USDC
    IERC20 public immutable WHYPE;

    ISwapRouter public immutable router;
    INonfungiblePositionManager public immutable positionManager;

    // ====== Percent constants (basis points) ======
    uint256 public constant DENOM = 10_000;
    uint256 public constant PCT_WHYPE = 500; // 5%
    uint256 public constant PCT_STABLE = 4_500; // 45%

    // ====== Per-user state ======
    mapping(address => uint256) public baseCredits; // BASE user deposited but not yet invested

    // LP positions (NFT) for 2 pools
    mapping(address => uint256) public positionWhypeId;
    mapping(address => uint128) public whypeLiquidity;
    mapping(address => uint24) public whypeFee; // fee tier used, needed to swap back

    mapping(address => uint256) public positionStableId;
    mapping(address => uint128) public stableLiquidity;
    mapping(address => uint24) public stableFee;

    event Deposited(address indexed user, uint256 amount);
    event Invested(
        address indexed user,
        uint256 baseForWhype,
        uint256 baseForStable,
        uint256 whypeOut,
        uint256 stableOut,
        uint256 posWhypeId,
        uint256 posStableId
    );
    event Rebalanced(
        address indexed user,
        uint256 newPosWhypeId,
        uint256 newPosStableId
    );
    event Withdrawn(address indexed user, uint256 baseReturned);

    struct InvestParams {
        // fee tier (e.g., 500 | 3000 | 10000)
        uint24 feeWhype;
        uint24 feeStable;
        // tick range for each pool
        int24 tickLowerWhype;
        int24 tickUpperWhype;
        int24 tickLowerStable;
        int24 tickUpperStable;
        // minimum out for the two swaps (slippage)
        uint256 minWhypeOut;
        uint256 minStableOut;
        // minimum amounts when minting LP
        uint256 amount0MinWhype;
        uint256 amount1MinWhype;
        uint256 amount0MinStable;
        uint256 amount1MinStable;
        uint256 deadline;
    }

    constructor(
        address _base,
        address _stable,
        address _whype,
        address _router,
        address _positionManager,
        address _owner
    ) Ownable(_owner) {
        require(
            _base != address(0) &&
                _stable != address(0) &&
                _whype != address(0),
            "zero token"
        );
        require(
            _router != address(0) && _positionManager != address(0),
            "zero router/pm"
        );

        BASE = IERC20(_base);
        STABLE = IERC20(_stable);
        WHYPE = IERC20(_whype);
        router = ISwapRouter(_router);
        positionManager = INonfungiblePositionManager(_positionManager);

        // Infinite approvals once (for router & position manager)
        BASE.approve(_router, type(uint256).max);
        STABLE.approve(_router, type(uint256).max);
        WHYPE.approve(_router, type(uint256).max);

        BASE.approve(_positionManager, type(uint256).max);
        STABLE.approve(_positionManager, type(uint256).max);
        WHYPE.approve(_positionManager, type(uint256).max);
    }

    // ====== Helpers ======
    function _sort(
        address a,
        address b
    ) internal pure returns (address token0, address token1, bool aIsToken1) {
        if (a < b) {
            return (a, b, false);
        }
        return (b, a, true); // a is token1
    }

    // ====== 1) deposit BASE ======
    function deposit(uint256 amount) external nonReentrant {
        require(amount > 0, "amount=0");
        BASE.safeTransferFrom(msg.sender, address(this), amount);
        baseCredits[msg.sender] += amount;
        emit Deposited(msg.sender, amount);
    }

    // ====== 2) invest: swap + add LP into the two pools ======
    function invest(InvestParams calldata p) public nonReentrant {
        _investFor(msg.sender, p);
    }

    function _investFor(address user, InvestParams calldata p) internal {
        uint256 credit = baseCredits[user];
        require(credit > 0, "no credit");
        require(
            positionWhypeId[user] == 0 && positionStableId[user] == 0,
            "already invested"
        );

        // Split the buckets according to the strategy
        uint256 baseSwapWhype = (credit * PCT_WHYPE) / DENOM; // 5%
        uint256 baseSwapStable = (credit * PCT_STABLE) / DENOM; // 45%
        uint256 baseLpWhype = baseSwapWhype; // 5% BASE kept for LP BASE/WHYPE
        uint256 baseLpStable = baseSwapStable; // 45% BASE kept for LP BASE/STABLE

        // Two swaps: BASE->WHYPE and BASE->STABLE (Uniswap v3 exactInputSingle)
        uint256 whypeOut = router.exactInputSingle(
            ISwapRouter.ExactInputSingleParams({
                tokenIn: address(BASE),
                tokenOut: address(WHYPE),
                fee: p.feeWhype,
                recipient: address(this),
                deadline: p.deadline,
                amountIn: baseSwapWhype,
                amountOutMinimum: p.minWhypeOut,
                sqrtPriceLimitX96: 0
            })
        );

        uint256 stableOut = router.exactInputSingle(
            ISwapRouter.ExactInputSingleParams({
                tokenIn: address(BASE),
                tokenOut: address(STABLE),
                fee: p.feeStable,
                recipient: address(this),
                deadline: p.deadline,
                amountIn: baseSwapStable,
                amountOutMinimum: p.minStableOut,
                sqrtPriceLimitX96: 0
            })
        );

        // Mint position 1: BASE/WHYPE
        {
            (address token0, address token1, bool baseIsToken1) = _sort(
                address(BASE),
                address(WHYPE)
            );
            uint256 amt0 = baseIsToken1 ? whypeOut : baseLpWhype;
            uint256 amt1 = baseIsToken1 ? baseLpWhype : whypeOut;

            (uint256 posId, uint128 liq, , ) = positionManager.mint(
                INonfungiblePositionManager.MintParams({
                    token0: token0,
                    token1: token1,
                    fee: p.feeWhype,
                    tickLower: p.tickLowerWhype,
                    tickUpper: p.tickUpperWhype,
                    amount0Desired: amt0,
                    amount1Desired: amt1,
                    amount0Min: p.amount0MinWhype,
                    amount1Min: p.amount1MinWhype,
                    recipient: address(this),
                    deadline: p.deadline
                })
            );
            positionWhypeId[user] = posId;
            whypeLiquidity[user] = liq;
            whypeFee[user] = p.feeWhype;
        }

        // Mint position 2: BASE/STABLE
        {
            (address token0, address token1, bool baseIsToken1) = _sort(
                address(BASE),
                address(STABLE)
            );
            uint256 amt0 = baseIsToken1 ? stableOut : baseLpStable;
            uint256 amt1 = baseIsToken1 ? baseLpStable : stableOut;

            (uint256 posId, uint128 liq, , ) = positionManager.mint(
                INonfungiblePositionManager.MintParams({
                    token0: token0,
                    token1: token1,
                    fee: p.feeStable,
                    tickLower: p.tickLowerStable,
                    tickUpper: p.tickUpperStable,
                    amount0Desired: amt0,
                    amount1Desired: amt1,
                    amount0Min: p.amount0MinStable,
                    amount1Min: p.amount1MinStable,
                    recipient: address(this),
                    deadline: p.deadline
                })
            );
            positionStableId[user] = posId;
            stableLiquidity[user] = liq;
            stableFee[user] = p.feeStable;
        }

        // After investing, user credit becomes 0 (fully allocated)
        baseCredits[user] = 0;

        emit Invested(
            user,
            baseLpWhype,
            baseLpStable,
            whypeOut,
            stableOut,
            positionWhypeId[user],
            positionStableId[user]
        );
    }

    // ====== Internal: close positions and pull tokens back to the contract ======
    function _closePositions(
        address user,
        uint256 deadline
    ) internal returns (uint256 baseAmt, uint256 whypeAmt, uint256 stableAmt) {
        // Track balances before closing positions
        uint256 baseBefore = BASE.balanceOf(address(this));
        uint256 whypeBefore = WHYPE.balanceOf(address(this));
        uint256 stableBefore = STABLE.balanceOf(address(this));

        // position 1: BASE/WHYPE
        if (positionWhypeId[user] != 0) {
            uint256 pid = positionWhypeId[user];
            uint128 liq = whypeLiquidity[user];

            positionManager.decreaseLiquidity(
                INonfungiblePositionManager.DecreaseLiquidityParams({
                    tokenId: pid,
                    liquidity: liq,
                    amount0Min: 0,
                    amount1Min: 0,
                    deadline: deadline
                })
            );
            positionManager.collect(
                INonfungiblePositionManager.CollectParams({
                    tokenId: pid,
                    recipient: address(this),
                    amount0Max: type(uint128).max,
                    amount1Max: type(uint128).max
                })
            );
            positionManager.burn(pid);
        }

        // position 2: BASE/STABLE
        if (positionStableId[user] != 0) {
            uint256 pid2 = positionStableId[user];
            uint128 liq2 = stableLiquidity[user];

            positionManager.decreaseLiquidity(
                INonfungiblePositionManager.DecreaseLiquidityParams({
                    tokenId: pid2,
                    liquidity: liq2,
                    amount0Min: 0,
                    amount1Min: 0,
                    deadline: deadline
                })
            );
            positionManager.collect(
                INonfungiblePositionManager.CollectParams({
                    tokenId: pid2,
                    recipient: address(this),
                    amount0Max: type(uint128).max,
                    amount1Max: type(uint128).max
                })
            );
            positionManager.burn(pid2);
        }

        // Calculate only the amounts collected from this user's positions
        baseAmt = BASE.balanceOf(address(this)) - baseBefore;
        whypeAmt = WHYPE.balanceOf(address(this)) - whypeBefore;
        stableAmt = STABLE.balanceOf(address(this)) - stableBefore;
    }

    // ====== Internal: swap everything back to BASE ======
    function _swapAllToBase(
        uint256 whypeAmt,
        uint24 feeWhype_,
        uint256 stableAmt,
        uint24 feeStable_,
        uint256 deadline
    ) internal returns (uint256 baseGained) {
        uint256 baseBefore = BASE.balanceOf(address(this));

        if (whypeAmt > 0) {
            router.exactInputSingle(
                ISwapRouter.ExactInputSingleParams({
                    tokenIn: address(WHYPE),
                    tokenOut: address(BASE),
                    fee: feeWhype_,
                    recipient: address(this),
                    deadline: deadline,
                    amountIn: whypeAmt,
                    amountOutMinimum: 0,
                    sqrtPriceLimitX96: 0
                })
            );
        }
        if (stableAmt > 0) {
            router.exactInputSingle(
                ISwapRouter.ExactInputSingleParams({
                    tokenIn: address(STABLE),
                    tokenOut: address(BASE),
                    fee: feeStable_,
                    recipient: address(this),
                    deadline: deadline,
                    amountIn: stableAmt,
                    amountOutMinimum: 0,
                    sqrtPriceLimitX96: 0
                })
            );
        }

        uint256 baseAfter = BASE.balanceOf(address(this));
        baseGained = baseAfter - baseBefore; // Only the amount gained from swaps
    }

    // ====== 3) rebalance: only owner or the user ======
    function rebalance(
        address user,
        InvestParams calldata p
    ) external nonReentrant {
        require(msg.sender == owner() || msg.sender == user, "not authorized");

        // close both positions and pull tokens back
        (uint256 bBASE, uint256 bWHYPE, uint256 bSTABLE) = _closePositions(
            user,
            p.deadline
        );
        // clear position state
        positionWhypeId[user] = 0;
        positionStableId[user] = 0;
        whypeLiquidity[user] = 0;
        stableLiquidity[user] = 0;

        // swap everything to BASE, credit it, then invest again
        uint256 baseGained = _swapAllToBase(
            bWHYPE,
            whypeFee[user],
            bSTABLE,
            stableFee[user],
            p.deadline
        );
        uint256 netBASE = bBASE + baseGained; // BASE from positions + BASE gained from swaps

        // credit the user and reinvest immediately
        baseCredits[user] += netBASE;
        _investFor(user, p);

        emit Rebalanced(user, positionWhypeId[user], positionStableId[user]);
    }

    // ====== 4) withdraw: remove LP, swap to BASE, return to user ======
    function withdraw() external nonReentrant {
        address user = msg.sender;

        // If the user has not invested and only deposited, return the credit
        if (positionWhypeId[user] == 0 && positionStableId[user] == 0) {
            uint256 credit = baseCredits[user];
            require(credit > 0, "nothing to withdraw");
            baseCredits[user] = 0;
            BASE.safeTransfer(user, credit);
            emit Withdrawn(user, credit);
            return;
        }

        // close positions & collect
        (uint256 bBASE, uint256 bWHYPE, uint256 bSTABLE) = _closePositions(
            user,
            block.timestamp + 1800
        );

        // clear position state (store fees first)
        uint24 feeW = whypeFee[user];
        uint24 feeS = stableFee[user];

        positionWhypeId[user] = 0;
        positionStableId[user] = 0;
        whypeLiquidity[user] = 0;
        stableLiquidity[user] = 0;
        whypeFee[user] = 0;
        stableFee[user] = 0;

        // swap non-BASE balances to BASE
        uint256 baseGained = _swapAllToBase(
            bWHYPE,
            feeW,
            bSTABLE,
            feeS,
            block.timestamp + 1800
        );

        // return all BASE (including any remaining credit)
        uint256 remainingCredit = baseCredits[user];
        baseCredits[user] = 0;

        uint256 payout = bBASE + baseGained; // BASE from positions + BASE gained from swaps
        payout += remainingCredit; // Plus any remaining credit

        // transfer out
        BASE.safeTransfer(user, payout);

        emit Withdrawn(user, payout);
    }

    // ====== IERC721Receiver ======
    function onERC721Received(
        address /*operator*/,
        address /*from*/,
        uint256 /*tokenId*/,
        bytes calldata /*data*/
    ) external pure override returns (bytes4) {
        return IERC721Receiver.onERC721Received.selector;
    }
}
