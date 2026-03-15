

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/MultiDexSwap.sol";
import {FeeManager} from "../src/Management.sol";

contract MultiDEXSwapForkTest is Test {
    FeeManager public feeManager;
    MultiDEXSwap public swapContract;
    
    // Real mainnet addresses
    address constant UNISWAP_V2_ROUTER = 0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24;
    address constant SUSHISWAP_ROUTER = 0x1b02dA8Cb0d097eB8D57A175b88c7D8b47997506;
    address constant PANCAKESWAP_ROUTER = 0x10ED43C718714eb63d5aA57B78B54704E256024E;
    
    // Popular token addresses on Ethereum mainnet
    address constant WBNB = 0xbb4CdB9CBd36B01bD1cBaEBF2De08d9173bc095c;
    address constant USDC = 0x8AC76a51cc950d9822D68b83fE1Ad97B32Cd580d;
    address constant DAI = 0x1AF3F329e8BE154074D8769D1FFa4eE058B1DBc3;
    address constant USDT = 0x55d398326f99059fF775485246999027B3197955;
    address constant WBTC = 0x54261774905f3e6E9718f2ABb10ed6555cae308a;
    
    address public owner;
    address public user;
    address public feeRecipient;
    
    // Whale addresses with large balances
    address constant WBNB_WHALE = 0x8F73b65B4caAf64FBA2aF91cC5D4a2A1318E5D8C;
    address constant USDC_WHALE = 0x8894E0a0c962CB723c1976a4421c95949bE2D4E3;
    address constant DAI_WHALE  = 0xF977814e90dA44bFA03b6295A0616a897441aceC;

    event SwapExecuted(
        address indexed user,
        address indexed tokenIn,
        address indexed tokenOut,
        uint256 amountIn,
        uint256 amountOut,
        uint256 fee,
        address router
    );

    function setUp() public {
        // Verify we're actually forked by checking chain ID
        require(block.chainid == 56, "Must fork BNB mainnet (chainid 56)");
        
        // Verify key contracts exist
        require(WBNB.code.length > 0, "WBNB contract not found - check RPC connection");
        require(UNISWAP_V2_ROUTER.code.length > 0, "Uniswap router not found");
        require(SUSHISWAP_ROUTER.code.length > 0, "SushiSwap router not found");
        require(PANCAKESWAP_ROUTER.code.length > 0, "ShibaSwap Router not found");
        
        owner = address(this);
        user = makeAddr("user");
        
        console.log("=== Fork Test Setup ===");
        console.log("Block number:", block.number);
        console.log("Chain ID:", block.chainid);
        console.log("WBNB code size:", WBNB.code.length);
        
        // Deploy FeeManager first
        feeManager = new FeeManager();
        feeRecipient = feeManager.getOwner();
        
        // Deploy swap contract
        swapContract = new MultiDEXSwap(
            address(feeManager),
            UNISWAP_V2_ROUTER,
            SUSHISWAP_ROUTER,
            PANCAKESWAP_ROUTER
        );
        
        // Fund user with ETH for gas
        vm.deal(user, 10 ether);
    }
    
    function testForkSwapWBNBtoUSDC() public {
        uint256 amountIn = 1 ether;
        
        // Get WBNB from whale
        vm.prank(WBNB_WHALE);
        IERC20(WBNB).transfer(user, amountIn);
        
        // Verify user received WBNB
        uint256 userWethBalance = IERC20(WBNB).balanceOf(user);
        require(userWethBalance >= amountIn, "Failed to get WBNB from whale");
        
        vm.startPrank(user);
        
        uint256 wethBefore = IERC20(WBNB).balanceOf(user);
        uint256 usdcBefore = IERC20(USDC).balanceOf(user);
        uint256 feeBefore = IERC20(USDC).balanceOf(feeRecipient);
        
        // Approve and get quotes
        IERC20(WBNB).approve(address(swapContract), amountIn);
        
        (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) = 
            swapContract.compareQuotes(WBNB, USDC, amountIn);
        
        console.log("=== WBNB to USDC Swap ===");
        console.log("Uniswap quote:", uniQuote / 1e18);
        console.log("SushiSwap quote:", sushiQuote / 1e18);
        console.log("ShibaSwap quote:", shibaQuote / 1e18);
        console.log("Estimated fee (50% of spread):", estimatedFee / 1e18);
        console.log("Estimated output:", estimatedOutput / 1e18);
        
        uint256 minOut = (estimatedOutput * 95) / 100; // 5% slippage tolerance
        
        vm.expectEmit(true, true, true, false);
        emit SwapExecuted(user, WBNB, USDC, amountIn, 0, 0, address(0)); // We don't check exact values
        
        uint256 amountOut = swapContract.swapTokens(
            WBNB,
            USDC,
            amountIn,
            minOut,
            block.timestamp + 600
        );
        
        vm.stopPrank();
        
        uint256 wethAfter = IERC20(WBNB).balanceOf(user);
        uint256 usdcAfter = IERC20(USDC).balanceOf(user);
        uint256 feeAfter = IERC20(USDC).balanceOf(feeRecipient);
        
        assertEq(wethBefore - wethAfter, amountIn, "WBNB not spent correctly");
        assertEq(usdcAfter - usdcBefore, amountOut, "USDC not received correctly");
        assertGt(amountOut, 0, "Should receive USDC");
        assertGe(amountOut, minOut, "Should receive at least minOut");
        
        uint256 feeCollected = feeAfter - feeBefore;
        assertGt(feeCollected, 0, "Should collect fees");
        
        console.log("USDC received by user:", amountOut / 1e18);
        console.log("Fee collected:", feeCollected / 1e18);
        console.log("Total output (user + fee):", (amountOut + feeCollected) / 1e18);
        
        // Verify contract has no leftover tokens
        assertEq(IERC20(USDC).balanceOf(address(swapContract)), 0, "Contract should have no USDC left");
        assertEq(IERC20(WBNB).balanceOf(address(swapContract)), 0, "Contract should have no WBNB left");
    }
    
    function testForkSwapUSDCtoDAI() public {
        uint256 amountIn = 200e6; // 200 USDC
        
        // Get USDC from whale
        vm.prank(USDC_WHALE);
        IERC20(USDC).transfer(user, amountIn);
        
        vm.startPrank(user);
        
        uint256 feeBefore = IERC20(DAI).balanceOf(feeRecipient);
        
        IERC20(USDC).approve(address(swapContract), amountIn);
        
        (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) = 
            swapContract.compareQuotes(USDC, DAI, amountIn);
        
        console.log("=== USDC to DAI Swap ===");
        console.log("Uniswap quote:", uniQuote);
        console.log("SushiSwap quote:", sushiQuote);
        console.log("ShibaSwap quote:", shibaQuote);
        console.log("Estimated fee:", estimatedFee);
        console.log("Estimated output:", estimatedOutput);
        
        uint256 minOut = (estimatedOutput * 95) / 100;
        
        uint256 amountOut = swapContract.swapTokens(
            USDC, 
            DAI, 
            amountIn, 
            minOut,
            block.timestamp + 600
        );
        
        vm.stopPrank();
        
        uint256 feeAfter = IERC20(DAI).balanceOf(feeRecipient);
        
        assertGt(amountOut, 0, "Should receive DAI");
        assertGt(feeAfter - feeBefore, 0, "Should collect fees");
        
        console.log("DAI received:", amountOut);
        console.log("Fee collected:", feeAfter - feeBefore);
        
        // Verify contract has no leftover tokens
        assertEq(IERC20(DAI).balanceOf(address(swapContract)), 0, "Contract should have no DAI left");
        assertEq(IERC20(USDC).balanceOf(address(swapContract)), 0, "Contract should have no USDC left");
    }
    
    function testForkSwapDAItoWBNB() public {
        uint256 amountIn = 500e18; // 500 DAI
        
        // Get DAI from whale
        vm.prank(DAI_WHALE);
        IERC20(DAI).transfer(user, amountIn);
        
        vm.startPrank(user);
        
        IERC20(DAI).approve(address(swapContract), amountIn);
        
        (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) = 
            swapContract.compareQuotes(DAI, WBNB, amountIn);
        
        console.log("=== DAI to WBNB Swap ===");
        console.log("Uniswap quote:", uniQuote);
        console.log("SushiSwap quote:", sushiQuote);
        console.log("ShibaSwap quote:", shibaQuote);
        console.log("Estimated fee:", estimatedFee);
        console.log("Estimated output:", estimatedOutput);
        
        uint256 minOut = (estimatedOutput * 95) / 100;
        
        uint256 amountOut = swapContract.swapTokens(
            DAI, 
            WBNB, 
            amountIn, 
            minOut,
            block.timestamp + 600
        );
        
        vm.stopPrank();
        
        assertGt(amountOut, 0, "Should receive WBNB");
        console.log("WBNB received:", amountOut);
        
        // Verify contract has no leftover tokens
        assertEq(IERC20(WBNB).balanceOf(address(swapContract)), 0, "Contract should have no WBNB left");
        assertEq(IERC20(DAI).balanceOf(address(swapContract)), 0, "Contract should have no DAI left");
    }
    
    function testForkMultipleSwapsAccumulateFees() public {
        uint256 amountIn = 0.05 ether;
        
        vm.prank(WBNB_WHALE);
        IERC20(WBNB).transfer(user, amountIn * 3);
        
        vm.startPrank(user);
        IERC20(WBNB).approve(address(swapContract), amountIn * 3);
        
        // Execute 3 swaps
        swapContract.swapTokens(
            WBNB, 
            USDC, 
            amountIn, 
            0,
            block.timestamp + 600
        );
        uint256 fees1 = IERC20(USDC).balanceOf(feeRecipient);
        
        swapContract.swapTokens(
            WBNB, 
            USDC, 
            amountIn, 
            0,
            block.timestamp + 600
        );
        uint256 fees2 = IERC20(USDC).balanceOf(feeRecipient);
        
        swapContract.swapTokens(
            WBNB, 
            USDC, 
            amountIn, 
            0,
            block.timestamp + 600
        );
        uint256 fees3 = IERC20(USDC).balanceOf(feeRecipient);
        
        vm.stopPrank();
        
        console.log("Fees after swap 1:", fees1);
        console.log("Fees after swap 2:", fees2);
        console.log("Fees after swap 3:", fees3);
        
        assertGt(fees2, fees1, "Fees should increase after swap 2");
        assertGt(fees3, fees2, "Fees should increase after swap 3");
        
        console.log("Total fees accumulated:", fees3);
    }
    
    function testForkSlippageProtectionWithRealPrices() public {
        uint256 amountIn = 0.1 ether;
        
        vm.prank(WBNB_WHALE);
        IERC20(WBNB).transfer(user, amountIn);
        
        vm.startPrank(user);
        IERC20(WBNB).approve(address(swapContract), amountIn);
        
        (, , , , uint256 estimatedOutput) = 
            swapContract.compareQuotes(WBNB, USDC, amountIn);

        uint256 unrealisticMin = (estimatedOutput * 110) / 100; // Expect 110% - impossible
        
        vm.expectRevert("Slippage too high");
        swapContract.swapTokens(
            WBNB, 
            USDC, 
            amountIn, 
            unrealisticMin,
            block.timestamp + 600
        );
        
        vm.stopPrank();
    }
    
    function testForkFeePercentageUpdate() public {
        uint256 amountIn = 0.1 ether;
        
        // Get quote with 50% fee
        (, , , uint256 fee50, uint256 output50) = 
            swapContract.compareQuotes(WBNB, USDC, amountIn);
        
        // Change fee to 30%
        feeManager.setFeePercentage(30);
        
        (, , , uint256 fee30, uint256 output30) = 
            swapContract.compareQuotes(WBNB, USDC, amountIn);
        
        console.log("Fee at 50%:", fee50);
        console.log("Output at 50%:", output50);
        console.log("Fee at 30%:", fee30);
        console.log("Output at 30%:", output30);
        
        assertLt(fee30, fee50, "30% fee should be less than 50% fee");
        assertGt(output30, output50, "Output should be higher with 30% fee");
        
        // Now execute a real swap with 30% fee
        vm.prank(WBNB_WHALE);
        IERC20(WBNB).transfer(user, amountIn);
        
        vm.startPrank(user);
        IERC20(WBNB).approve(address(swapContract), amountIn);
        
        uint256 feeBefore = IERC20(USDC).balanceOf(feeRecipient);
        uint256 amountOut = swapContract.swapTokens(
            WBNB, 
            USDC, 
            amountIn, 
            0,
            block.timestamp + 600
        );
        uint256 feeAfter = IERC20(USDC).balanceOf(feeRecipient);
        
        vm.stopPrank();
        
        uint256 actualFee = feeAfter - feeBefore;
        console.log("Actual fee collected at 30%:", actualFee);
        console.log("User received:", amountOut);
    }

    function testForkLowLiquidityPairHandling() public {
        // Try a less liquid pair - might have higher spreads
        uint256 amountIn = 0.005 ether;
        
        vm.prank(WBNB_WHALE);
        IERC20(WBNB).transfer(user, amountIn);
        
        vm.startPrank(user);
        IERC20(WBNB).approve(address(swapContract), amountIn);
        
        (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 fee, uint256 output) = 
            swapContract.compareQuotes(WBNB, DAI, amountIn);
        
        console.log("=== Low Liquidity Test - WBNB to USDT ===");
        console.log("Uniswap quote:", uniQuote);
        console.log("SushiSwap quote:", sushiQuote);
        console.log("ShibaSwap quote:", shibaQuote);
        console.log("Spread fee:", fee);
        console.log("Expected output:", output);
        
        // Even with low liquidity, should get at least one valid quote
        bool hasValidQuote = uniQuote > 0 || sushiQuote > 0 || shibaQuote > 0;
        assertTrue(hasValidQuote, "Should have at least one valid quote");
        
        if (output > 0) {
            uint256 minOut = (output * 90) / 100; // More slippage tolerance for low liquidity
            
            uint256 amountOut = swapContract.swapTokens(
                WBNB,
                DAI,
                amountIn,
                minOut,
                block.timestamp + 600
            );
            
            assertGt(amountOut, 0, "Should receive USDT");
            console.log("USDT received:", amountOut);
        }
        
        vm.stopPrank();
    }

    function testForkDeadlineEnforcement() public {
        uint256 amountIn = 0.01 ether;
        
        vm.prank(WBNB_WHALE);
        IERC20(WBNB).transfer(user, amountIn);
        
        vm.startPrank(user);
        IERC20(WBNB).approve(address(swapContract), amountIn);
        
        // Try to swap with deadline in the past
        vm.expectRevert("Transaction expired");
        swapContract.swapTokens(
            WBNB,
            USDC,
            amountIn,
            0,
            block.timestamp - 1
        );
        
        vm.stopPrank();
    }

    function testForkCompareWithDirectSwap() public {
        uint256 amountIn = 0.05 ether;
        
        // Get quotes from our contract
        (uint256 ourUniQuote, uint256 ourSushiQuote, , , uint256 ourOutput) = 
            swapContract.compareQuotes(WBNB, USDC, amountIn);
        
        console.log("=== Comparison with Direct DEX Quotes ===");
        console.log("Our Uniswap quote:", ourUniQuote);
        console.log("Our SushiSwap quote:", ourSushiQuote);
        console.log("Our output (after fees):", ourOutput);
        
        // Verify we're getting reasonable quotes (non-zero)
        assertGt(ourUniQuote, 0, "Should get Uniswap quote");
        assertGt(ourSushiQuote, 0, "Should get SushiSwap quote");
        assertGt(ourOutput, 0, "Should have positive output");
        
        // Output should be less than best quote (because of our fee)
        uint256 bestQuote = ourUniQuote > ourSushiQuote ? ourUniQuote : ourSushiQuote;
        assertLt(ourOutput, bestQuote, "Our output should be less than best quote due to fee");
    }
}