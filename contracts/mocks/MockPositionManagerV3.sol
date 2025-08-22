// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface INonfungiblePositionManager {
    struct MintParams {
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        address recipient;
        uint256 deadline;
    }

    struct IncreaseLiquidityParams {
        uint256 tokenId;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    struct DecreaseLiquidityParams {
        uint256 tokenId;
        uint128 liquidity;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    struct CollectParams {
        uint256 tokenId;
        address recipient;
        uint128 amount0Max;
        uint128 amount1Max;
    }

    function mint(
        MintParams calldata params
    )
        external
        payable
        returns (
            uint256 tokenId,
            uint128 liquidity,
            uint256 amount0,
            uint256 amount1
        );

    function increaseLiquidity(
        IncreaseLiquidityParams calldata params
    )
        external
        payable
        returns (uint128 liquidity, uint256 amount0, uint256 amount1);

    function decreaseLiquidity(
        DecreaseLiquidityParams calldata params
    ) external payable returns (uint256 amount0, uint256 amount1);

    function collect(
        CollectParams calldata params
    ) external payable returns (uint256 amount0, uint256 amount1);

    function burn(uint256 tokenId) external payable;
}

contract MockPositionManagerV3 is INonfungiblePositionManager {
    struct Position {
        address owner;
        address token0;
        address token1;
        uint24  fee;
        int24   tickLower;
        int24   tickUpper;
        uint128 liquidity;
        uint256 amt0;
        uint256 amt1;
        uint256 owed0;
        uint256 owed1;
    }

    uint256 public nextId = 1;
    mapping(uint256 => Position) public positions;

    function mint(MintParams calldata p)
        external
        payable
        override
        returns (uint256 tokenId, uint128 liquidity, uint256 amount0, uint256 amount1)
    {
        IERC20(p.token0).transferFrom(msg.sender, address(this), p.amount0Desired);
        IERC20(p.token1).transferFrom(msg.sender, address(this), p.amount1Desired);

        tokenId = nextId++;
        liquidity = uint128(p.amount0Desired < p.amount1Desired ? p.amount0Desired : p.amount1Desired);
        amount0 = p.amount0Desired;
        amount1 = p.amount1Desired;

        positions[tokenId] = Position({
            owner: msg.sender,
            token0: p.token0,
            token1: p.token1,
            fee: p.fee,
            tickLower: p.tickLower,
            tickUpper: p.tickUpper,
            liquidity: liquidity,
            amt0: amount0,
            amt1: amount1,
            owed0: 0,
            owed1: 0
        });
    }

    function increaseLiquidity(IncreaseLiquidityParams calldata p)
        external
        payable
        override
        returns (uint128 liquidity, uint256 amount0, uint256 amount1)
    {
        Position storage pos = positions[p.tokenId];
        require(pos.owner == msg.sender, "not owner");
        IERC20(pos.token0).transferFrom(msg.sender, address(this), p.amount0Desired);
        IERC20(pos.token1).transferFrom(msg.sender, address(this), p.amount1Desired);

        pos.amt0 += p.amount0Desired;
        pos.amt1 += p.amount1Desired;
        pos.liquidity += uint128(p.amount0Desired < p.amount1Desired ? p.amount0Desired : p.amount1Desired);

        return (pos.liquidity, p.amount0Desired, p.amount1Desired);
    }

    function decreaseLiquidity(DecreaseLiquidityParams calldata p)
        external
        payable
        override
        returns (uint256 amount0, uint256 amount1)
    {
        Position storage pos = positions[p.tokenId];
        require(pos.owner == msg.sender, "not owner");

        amount0 = pos.amt0;
        amount1 = pos.amt1;
        pos.amt0 = 0;
        pos.amt1 = 0;
        pos.owed0 += amount0;
        pos.owed1 += amount1;
        pos.liquidity = 0;
    }

    function collect(CollectParams calldata p)
        external
        payable
        override
        returns (uint256 amount0, uint256 amount1)
    {
        Position storage pos = positions[p.tokenId];
        require(pos.owner == msg.sender, "not owner");
        amount0 = pos.owed0;
        amount1 = pos.owed1;
        pos.owed0 = 0;
        pos.owed1 = 0;
        IERC20(pos.token0).transfer(p.recipient, amount0);
        IERC20(pos.token1).transfer(p.recipient, amount1);
    }

    function burn(uint256 tokenId) external payable override {
        Position storage pos = positions[tokenId];
        require(pos.owner == msg.sender, "not owner");
        delete positions[tokenId];
    }
}
