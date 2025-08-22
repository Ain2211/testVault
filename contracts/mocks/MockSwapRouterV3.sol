// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ISwapRouter} from "@uniswap/v3-periphery/contracts/interfaces/ISwapRouter.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract MockSwapRouterV3 is ISwapRouter {
    function exactInputSingle(
        ExactInputSingleParams calldata params
    ) external payable returns (uint256 amountOut) {
        if (params.deadline < block.timestamp) {
            revert("deadline expired");
        }
        IERC20(params.tokenIn).transferFrom(
            msg.sender,
            address(this),
            params.amountIn
        );
        IERC20(params.tokenOut).transfer(params.recipient, params.amountIn);
        return params.amountIn;
    }

    function exactInput(
        ExactInputParams calldata params
    ) external payable returns (uint256 amountOut) {
        if (params.deadline < block.timestamp) {
            revert("deadline expired");
        }
        // Mock implementation - just return the input amount
        // In a real implementation, this would decode the path and perform multi-hop swaps
        return params.amountIn;
    }

    function exactOutputSingle(
        ExactOutputSingleParams calldata params
    ) external payable returns (uint256 amountIn) {
        if (params.deadline < block.timestamp) {
            revert("deadline expired");
        }
        // Mock implementation - transfer the required output amount
        IERC20(params.tokenOut).transfer(params.recipient, params.amountOut);
        // Return the input amount (mock 1:1 ratio)
        return params.amountOut;
    }

    function exactOutput(
        ExactOutputParams calldata params
    ) external payable returns (uint256 amountIn) {
        if (params.deadline < block.timestamp) {
            revert("deadline expired");
        }
        // Mock implementation - just return the output amount
        // In a real implementation, this would decode the path and perform multi-hop swaps
        return params.amountOut;
    }

    function uniswapV3SwapCallback(
        int256 amount0Delta,
        int256 amount1Delta,
        bytes calldata data
    ) external {
        // Mock implementation - this is called by pools after swaps
        // In a real implementation, this would handle token transfers to the pool
        // For mocking purposes, we just accept the callback without doing anything
    }
}
