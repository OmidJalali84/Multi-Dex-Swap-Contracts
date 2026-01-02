// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/MultiDexSwap.sol";


contract MultiDEXSwapForkTest is Test {
    MultiDEXSwap public swapContract;
    
    // Real mainnet addresses
    address constant UNISWAP_V2_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant SUSHISWAP_ROUTER = 0xd9e1cE17f2641f24aE83637ab66a2cca9C378B9F;
    address constant SHIBASWAP_ROUTER = 0x03f7724180AA6b939894B5Ca4314783B0b36b329; // No PancakeSwap on Ethereum
    
    // Popular token addresses on Ethereum mainnet
    address constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    address constant USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;
    address constant WBTC = 0x2260FAC5E5542a773Aa44fBCfeDf7C193bc2C599;
    
    address public owner;
    address public user;
    
    // Whale addresses with large balances
    address constant WETH_WHALE = 0xF977814e90dA44bFA03b6295A0616a897441aceC;
    address constant USDC_WHALE = 0x55FE002aefF02F77364de339a1292923A15844B8;
    address constant DAI_WHALE  = 0x28C6c06298d514Db089934071355E5743bf21d60;

    function setUp() public {
        // Verify we're actually forked by checking chain ID
        require(block.chainid == 1, "Must fork Ethereum mainnet (chainid 1)");
        
        // Verify key contracts exist
        require(WETH.code.length > 0, "WETH contract not found - check RPC connection");
        require(UNISWAP_V2_ROUTER.code.length > 0, "Uniswap router not found");
        require(SUSHISWAP_ROUTER.code.length > 0, "SushiSwap router not found");
        require(SHIBASWAP_ROUTER.code.length > 0,"shibaSwap Router not found");
        
        owner = address(this);
        user = makeAddr("user");
        
        console.log("=== Fork Test Setup ===");
        console.log("Block number:", block.number);
        console.log("Chain ID:", block.chainid);
        console.log("WETH code size:", WETH.code.length);
        
        // Deploy swap contract
        swapContract = new MultiDEXSwap(
            UNISWAP_V2_ROUTER,
            SUSHISWAP_ROUTER,
            SHIBASWAP_ROUTER
        );
        
        // Fund user with ETH for gas
        vm.deal(user, 10 ether);
    }
    
    function testForkSwapWETHtoUSDC() public {
        uint256 amountIn = 0.1 ether;
        
        // Get WETH from whale
        vm.prank(WETH_WHALE);
        IERC20(WETH).transfer(user, amountIn);
        
        // Verify user received WETH
        uint256 userWethBalance = IERC20(WETH).balanceOf(user);
        require(userWethBalance >= amountIn, "Failed to get WETH from whale");
        
        vm.startPrank(user);
        
        uint256 wethBefore = IERC20(WETH).balanceOf(user);
        uint256 usdcBefore = IERC20(USDC).balanceOf(user);
        
        // Approve and get quotes
        IERC20(WETH).approve(address(swapContract), amountIn);
        
        (uint256 uniQuote, uint256 sushiQuote,uint256 shibaQuote , string memory bestDex) = 
            swapContract.compareQuotes(WETH, USDC, amountIn);
        
        console.log("=== WETH to USDC Swap ===");
        console.log("Uniswap quote:", uniQuote);
        console.log("SushiSwap quote:", sushiQuote);
        console.log("Best DEX:", bestDex);
        
       
        // Compare 3 quotes
        uint256 bestQuote = uniQuote;

        if (sushiQuote > bestQuote) {
            bestQuote = sushiQuote;
        }

        if (shibaQuote > bestQuote) {
            bestQuote = shibaQuote;
        }
        uint256 minOut = (bestQuote * 95) / 100; // 5% slippage
        
        uint256 amountOut = swapContract.swapTokens(
            WETH,
            USDC,
            amountIn,
            minOut
        );
        
        vm.stopPrank();
        
        uint256 wethAfter = IERC20(WETH).balanceOf(user);
        uint256 usdcAfter = IERC20(USDC).balanceOf(user);
        
        assertEq(wethBefore - wethAfter, amountIn, "WETH not spent");
        assertEq(usdcAfter - usdcBefore, amountOut, "USDC not received");
        assertGt(amountOut, 0, "Should receive USDC");
        
        console.log("USDC received after 2% fee:", amountOut);
    }
    
    function testForkSwapUSDCtoDAI() public {
        uint256 amountIn = 200e6; // 200 USDC
        
        // Get USDC from whale
        vm.prank(USDC_WHALE);
        IERC20(USDC).transfer(user, amountIn);
        
        vm.startPrank(user);
        
        IERC20(USDC).approve(address(swapContract), amountIn);
        
        (uint256 uniQuote, uint256 sushiQuote,uint256 shibaQuote , string memory bestDex) = 
            swapContract.compareQuotes(USDC, DAI, amountIn);
        
        console.log("=== USDC to DAI Swap ===");
        console.log("Uniswap quote:", uniQuote);
        console.log("SushiSwap quote:", sushiQuote);
        console.log("Best DEX:", bestDex);
        
        
        // Compare 3 quotes
        uint256 bestQuote = uniQuote;

        if (sushiQuote > bestQuote) {
            bestQuote = sushiQuote;
        }

        if (shibaQuote > bestQuote) {
            bestQuote = shibaQuote;
        }
        uint256 minOut = (bestQuote * 95) / 100;
        
        uint256 amountOut = swapContract.swapTokens(USDC, DAI, amountIn, minOut);
        
        vm.stopPrank();
        
        assertGt(amountOut, 0, "Should receive DAI");
        console.log("DAI received:", amountOut);
    }
    
    function testForkSwapDAItoWETH() public {
        uint256 amountIn = 500e18; // 500 DAI
        
        // Get DAI from whale
        vm.prank(DAI_WHALE);
        IERC20(DAI).transfer(user, amountIn);
        
        vm.startPrank(user);
        
        IERC20(DAI).approve(address(swapContract), amountIn);
        
        (uint256 uniQuote, uint256 sushiQuote,uint256 shibaQuote , string memory bestDex) = 
            swapContract.compareQuotes(DAI, WETH, amountIn);
        
        console.log("=== DAI to WETH Swap ===");
        console.log("Uniswap quote:", uniQuote);
        console.log("SushiSwap quote:", sushiQuote);
        console.log("Best DEX:", bestDex);
        
        uint256 bestQuote = uniQuote;

        if (sushiQuote > bestQuote) {
            bestQuote = sushiQuote;
        }

        if (shibaQuote > bestQuote) {
            bestQuote = shibaQuote;
        }
        uint256 minOut = (bestQuote * 95) / 100;
        
        uint256 amountOut = swapContract.swapTokens(DAI, WETH, amountIn, minOut);
        
        vm.stopPrank();
        
        assertGt(amountOut, 0, "Should receive WETH");
        console.log("WETH received:", amountOut);
    }
    
    function testForkPriceComparisonAccuracy() public view {
        uint256 amountIn = 0.1 ether;
        
        (uint256 uniQuote, uint256 sushiQuote,uint256 shibaQuote , string memory bestDex) = 
            swapContract.compareQuotes(WETH, USDC, amountIn);
        
        console.log("=== Price Comparison ===");
        console.log("Uniswap:", uniQuote);
        console.log("SushiSwap:", sushiQuote);
        console.log("shibaSwap",shibaQuote);
        console.log("Best DEX:", bestDex);
        
        assertGt(uniQuote, 0, "Uniswap quote should be valid");
        assertGt(sushiQuote, 0, "SushiSwap quote should be valid");
        assertGt(shibaQuote, 0, "ShibaSwap quote should be valid");
        
        uint256 maxQuote = uniQuote;
        string memory expectedDex = "Uniswap";

        if (sushiQuote > maxQuote) {
            maxQuote = sushiQuote;
            expectedDex = "SushiSwap";
        }
        if (shibaQuote > maxQuote) {
            maxQuote = shibaQuote;
            expectedDex = "ShibaSwap";
        }

        assertEq(bestDex, expectedDex, "Best DEX selection is wrong");
        }
    
    function testForkMultipleSwapsAccumulateFees() public {
        uint256 amountIn = 0.05 ether;
        
        
        vm.prank(WETH_WHALE);
        IERC20(WETH).transfer(user, amountIn * 3);
        
        vm.startPrank(user);
        IERC20(WETH).approve(address(swapContract), amountIn * 3);
        
        // Execute 3 swaps
        swapContract.swapTokens(WETH, USDC, amountIn, 0);
        uint256 fees1 = IERC20(USDC).balanceOf(address(swapContract));
        
        swapContract.swapTokens(WETH, USDC, amountIn, 0);
        uint256 fees2 = IERC20(USDC).balanceOf(address(swapContract));
        
        swapContract.swapTokens(WETH, USDC, amountIn, 0);
        uint256 fees3 = IERC20(USDC).balanceOf(address(swapContract));
        
        vm.stopPrank();
        
        console.log("Fees after swap 1:", fees1);
        console.log("Fees after swap 2:", fees2);
        console.log("Fees after swap 3:", fees3);
        
        assertGt(fees2, fees1, "Fees should increase");
        assertGt(fees3, fees2, "Fees should keep increasing");
        
        // Withdraw fees
        uint256 ownerBalanceBefore = IERC20(USDC).balanceOf(owner);
        swapContract.withdrawFees(USDC);
        uint256 ownerBalanceAfter = IERC20(USDC).balanceOf(owner);
        
        assertEq(ownerBalanceAfter - ownerBalanceBefore, fees3, "Should withdraw all fees");
    }
    
    function testForkSlippageProtectionWithRealPrices() public {
        uint256 amountIn = 0.1 ether;
        
        vm.prank(WETH_WHALE);
        IERC20(WETH).transfer(user, amountIn);
        
        vm.startPrank(user);
        IERC20(WETH).approve(address(swapContract), amountIn);
        
        (uint256 uniQuote, uint256 sushiQuote,uint256 shibaQuote , ) = 
            swapContract.compareQuotes(WETH, USDC, amountIn);
        
        uint256 bestQuote = uniQuote;
        if (sushiQuote > bestQuote) bestQuote = sushiQuote;
        if (shibaQuote > bestQuote) bestQuote = shibaQuote;

        uint256 unrealisticMin = (bestQuote * 110) / 100; // Expect 110% - impossible
        
        vm.expectRevert("Slippage too high");
        swapContract.swapTokens(WETH, USDC, amountIn, unrealisticMin);
        
        vm.stopPrank();
    }
    
    
    function testForkCompareWithDirectDEXSwap() public {
        uint256 amountIn = 0.1 ether;
        
        // Get 0.2 WETH
        vm.prank(WETH_WHALE);
        IERC20(WETH).transfer(user, amountIn*2 );
        
        vm.startPrank(user);
        
        // Swap through our contract
        IERC20(WETH).approve(address(swapContract), amountIn);
        uint256 ourOutput = swapContract.swapTokens(WETH, USDC, amountIn, 0);
        
        // Direct swap for comparison
        (, , , string memory bestDex) = swapContract.compareQuotes(WETH, USDC, amountIn);
        
        address bestRouter = keccak256(bytes(bestDex)) == keccak256(bytes("Uniswap"))
            ? UNISWAP_V2_ROUTER
            : SUSHISWAP_ROUTER;
        
        IERC20(WETH).approve(bestRouter, amountIn);
        
        address[] memory path = new address[](2);
        path[0] = WETH;
        path[1] = USDC;
        
        uint256[] memory amounts = IUniswapV2Router(bestRouter).swapExactTokensForTokens(
            amountIn,
            0,
            path,
            user,
            block.timestamp + 300
        );
        
        uint256 directOutput = amounts[1];
        
        vm.stopPrank();
        
        console.log("Our contract output (2% fee):", ourOutput);
        console.log("Direct swap output (no fee):", directOutput);
        
        // Our output should be ~98% of direct (2% fee)
        uint256 expected = (directOutput * 98) / 100;
        assertApproxEqRel(ourOutput, expected, 0.02e18, "Fee calculation off");
    }
}