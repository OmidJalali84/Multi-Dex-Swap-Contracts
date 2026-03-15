// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.20;

// import "forge-std/Test.sol";
// import "forge-std/console.sol";
// import "../src/MultiDexSwap.sol";
// import {FeeManager} from "../src/Management.sol";

// contract MultiDEXSwapForkTest is Test {
//     FeeManager public feeManager;
//     MultiDEXSwap public swapContract;

//     // Real mainnet addresses
//     address constant UNISWAP_V2_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
//     address constant SUSHISWAP_ROUTER = 0xd9e1cE17f2641f24aE83637ab66a2cca9C378B9F;
//     address constant SHIBASWAP_ROUTER = 0x03f7724180AA6b939894B5Ca4314783B0b36b329;

//     // Popular token addresses on Ethereum mainnet
//     address constant WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
//     address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
//     address constant DAI = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
//     address constant USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;
//     address constant WBTC = 0x2260FAC5E5542a773Aa44fBCfeDf7C193bc2C599;

//     address public owner;
//     address public user;
//     address public feeRecipient;

//     // Whale addresses with large balances
//     address constant WETH_WHALE = 0xF977814e90dA44bFA03b6295A0616a897441aceC;
//     address constant USDC_WHALE = 0x55FE002aefF02F77364de339a1292923A15844B8;
//     address constant DAI_WHALE = 0x28C6c06298d514Db089934071355E5743bf21d60;

//     event SwapExecuted(
//         address indexed user,
//         address indexed tokenIn,
//         address indexed tokenOut,
//         uint256 amountIn,
//         uint256 amountOut,
//         uint256 fee,
//         address router
//     );

//     function setUp() public {
//         // Verify we're actually forked by checking chain ID
//         require(block.chainid == 1, "Must fork Ethereum mainnet (chainid 1)");

//         // Verify key contracts exist
//         require(WETH.code.length > 0, "WETH contract not found - check RPC connection");
//         require(UNISWAP_V2_ROUTER.code.length > 0, "Uniswap router not found");
//         require(SUSHISWAP_ROUTER.code.length > 0, "SushiSwap router not found");
//         require(SHIBASWAP_ROUTER.code.length > 0, "ShibaSwap Router not found");

//         owner = address(1);
//         user = makeAddr("user");

//         console.log("=== Fork Test Setup ===");
//         console.log("Block number:", block.number);
//         console.log("Chain ID:", block.chainid);
//         console.log("WETH code size:", WETH.code.length);

//         vm.startPrank(owner);
//         // Deploy FeeManager first
//         feeManager = new FeeManager();
//         vm.stopPrank();
//         feeRecipient = feeManager.getOwner();

//         // Deploy swap contract
//         swapContract = new MultiDEXSwap(address(feeManager), UNISWAP_V2_ROUTER, SUSHISWAP_ROUTER, SHIBASWAP_ROUTER);

//         // Fund user with ETH for gas
//         vm.deal(user, 10 ether);
//     }

//     function testForkSwapWETHtoUSDC() public {
//         uint256 amountIn = 0.1 ether;

//         // Get WETH from whale
//         vm.prank(WETH_WHALE);
//         IERC20(WETH).transfer(user, amountIn);

//         // Verify user received WETH
//         uint256 userWethBalance = IERC20(WETH).balanceOf(user);
//         require(userWethBalance >= amountIn, "Failed to get WETH from whale");

//         vm.startPrank(user);

//         uint256 wethBefore = IERC20(WETH).balanceOf(user);
//         uint256 usdcBefore = IERC20(USDC).balanceOf(user);
//         uint256 feeBefore = IERC20(USDC).balanceOf(feeRecipient);

//         // Approve and get quotes
//         IERC20(WETH).approve(address(swapContract), amountIn);

//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.compareQuotes(WETH, USDC, amountIn);

//         console.log("=== WETH to USDC Swap ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated fee (50% of spread):", estimatedFee);
//         console.log("Estimated output:", estimatedOutput);

//         uint256 minOut = (estimatedOutput * 95) / 100; // 5% slippage tolerance

//         vm.expectEmit(true, true, true, false);
//         emit SwapExecuted(user, WETH, USDC, amountIn, 0, 0, address(0)); // We don't check exact values

//         uint256 amountOut = swapContract.swapTokens(WETH, USDC, amountIn, minOut, block.timestamp + 600);

//         vm.stopPrank();

//         uint256 wethAfter = IERC20(WETH).balanceOf(user);
//         uint256 usdcAfter = IERC20(USDC).balanceOf(user);
//         uint256 feeAfter = IERC20(USDC).balanceOf(feeRecipient);

//         assertEq(wethBefore - wethAfter, amountIn, "WETH not spent correctly");
//         assertEq(usdcAfter - usdcBefore, amountOut, "USDC not received correctly");
//         assertGt(amountOut, 0, "Should receive USDC");
//         assertGe(amountOut, minOut, "Should receive at least minOut");

//         uint256 feeCollected = feeAfter - feeBefore;
//         assertGt(feeCollected, 0, "Should collect fees");

//         console.log("USDC received by user:", amountOut);
//         console.log("Fee collected:", feeCollected);
//         console.log("Total output (user + fee):", amountOut + feeCollected);

//         // Verify contract has no leftover tokens
//         assertEq(IERC20(USDC).balanceOf(address(swapContract)), 0, "Contract should have no USDC left");
//         assertEq(IERC20(WETH).balanceOf(address(swapContract)), 0, "Contract should have no WETH left");
//     }

//     function testForkSwapUSDCtoDAI() public {
//         uint256 amountIn = 200e6; // 200 USDC

//         // Get USDC from whale
//         vm.prank(USDC_WHALE);
//         IERC20(USDC).transfer(user, amountIn);

//         vm.startPrank(user);

//         uint256 feeBefore = IERC20(DAI).balanceOf(feeRecipient);

//         IERC20(USDC).approve(address(swapContract), amountIn);

//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.compareQuotes(USDC, DAI, amountIn);

//         console.log("=== USDC to DAI Swap ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated fee:", estimatedFee);
//         console.log("Estimated output:", estimatedOutput);

//         uint256 minOut = (estimatedOutput * 95) / 100;

//         uint256 amountOut = swapContract.swapTokens(USDC, DAI, amountIn, minOut, block.timestamp + 600);

//         vm.stopPrank();

//         uint256 feeAfter = IERC20(DAI).balanceOf(feeRecipient);

//         assertGt(amountOut, 0, "Should receive DAI");
//         assertGt(feeAfter - feeBefore, 0, "Should collect fees");

//         console.log("DAI received:", amountOut);
//         console.log("Fee collected:", feeAfter - feeBefore);

//         // Verify contract has no leftover tokens
//         assertEq(IERC20(DAI).balanceOf(address(swapContract)), 0, "Contract should have no DAI left");
//         assertEq(IERC20(USDC).balanceOf(address(swapContract)), 0, "Contract should have no USDC left");
//     }

//     function testForkSwapDAItoWETH() public {
//         uint256 amountIn = 500e18; // 500 DAI

//         // Get DAI from whale
//         vm.prank(DAI_WHALE);
//         IERC20(DAI).transfer(user, amountIn);

//         vm.startPrank(user);

//         IERC20(DAI).approve(address(swapContract), amountIn);

//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.compareQuotes(DAI, WETH, amountIn);

//         console.log("=== DAI to WETH Swap ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated fee:", estimatedFee);
//         console.log("Estimated output:", estimatedOutput);

//         uint256 minOut = (estimatedOutput * 95) / 100;

//         uint256 amountOut = swapContract.swapTokens(DAI, WETH, amountIn, minOut, block.timestamp + 600);

//         vm.stopPrank();

//         assertGt(amountOut, 0, "Should receive WETH");
//         console.log("WETH received:", amountOut);

//         // Verify contract has no leftover tokens
//         assertEq(IERC20(WETH).balanceOf(address(swapContract)), 0, "Contract should have no WETH left");
//         assertEq(IERC20(DAI).balanceOf(address(swapContract)), 0, "Contract should have no DAI left");
//     }

//     function testForkMultipleSwapsAccumulateFees() public {
//         uint256 amountIn = 0.05 ether;

//         vm.prank(WETH_WHALE);
//         IERC20(WETH).transfer(user, amountIn * 3);

//         vm.startPrank(user);
//         IERC20(WETH).approve(address(swapContract), amountIn * 3);

//         // Execute 3 swaps
//         swapContract.swapTokens(WETH, USDC, amountIn, 0, block.timestamp + 600);
//         uint256 fees1 = IERC20(USDC).balanceOf(feeRecipient);

//         swapContract.swapTokens(WETH, USDC, amountIn, 0, block.timestamp + 600);
//         uint256 fees2 = IERC20(USDC).balanceOf(feeRecipient);

//         swapContract.swapTokens(WETH, USDC, amountIn, 0, block.timestamp + 600);
//         uint256 fees3 = IERC20(USDC).balanceOf(feeRecipient);

//         vm.stopPrank();

//         console.log("Fees after swap 1:", fees1);
//         console.log("Fees after swap 2:", fees2);
//         console.log("Fees after swap 3:", fees3);

//         assertGt(fees2, fees1, "Fees should increase after swap 2");
//         assertGt(fees3, fees2, "Fees should increase after swap 3");

//         console.log("Total fees accumulated:", fees3);
//     }

//     function testForkSlippageProtectionWithRealPrices() public {
//         uint256 amountIn = 0.1 ether;

//         vm.prank(WETH_WHALE);
//         IERC20(WETH).transfer(user, amountIn);

//         vm.startPrank(user);
//         IERC20(WETH).approve(address(swapContract), amountIn);

//         (,,,, uint256 estimatedOutput) = swapContract.compareQuotes(WETH, USDC, amountIn);

//         uint256 unrealisticMin = (estimatedOutput * 110) / 100; // Expect 110% - impossible

//         vm.expectRevert("Slippage too high");
//         swapContract.swapTokens(WETH, USDC, amountIn, unrealisticMin, block.timestamp + 600);

//         vm.stopPrank();
//     }

//     function testForkFeePercentageUpdate() public {
//         uint256 amountIn = 0.1 ether;

//         // Get quote with 50% fee
//         (,,, uint256 fee50, uint256 output50) = swapContract.compareQuotes(WETH, USDC, amountIn);

//         vm.prank(owner);
//         // Change fee to 30%
//         feeManager.setFeePercentage(30);

//         (,,, uint256 fee30, uint256 output30) = swapContract.compareQuotes(WETH, USDC, amountIn);

//         console.log("Fee at 50%:", fee50);
//         console.log("Output at 50%:", output50);
//         console.log("Fee at 30%:", fee30);
//         console.log("Output at 30%:", output30);

//         assertLt(fee30, fee50, "30% fee should be less than 50% fee");
//         assertGt(output30, output50, "Output should be higher with 30% fee");

//         // Now execute a real swap with 30% fee
//         vm.prank(WETH_WHALE);
//         IERC20(WETH).transfer(user, amountIn);

//         vm.startPrank(user);
//         IERC20(WETH).approve(address(swapContract), amountIn);

//         uint256 feeBefore = IERC20(USDC).balanceOf(feeRecipient);
//         uint256 amountOut = swapContract.swapTokens(WETH, USDC, amountIn, 0, block.timestamp + 600);
//         uint256 feeAfter = IERC20(USDC).balanceOf(feeRecipient);

//         vm.stopPrank();

//         uint256 actualFee = feeAfter - feeBefore;
//         console.log("Actual fee collected at 30%:", actualFee);
//         console.log("User received:", amountOut);
//     }

//     function testForkLowLiquidityPairHandling() public {
//         // Try a less liquid pair - might have higher spreads
//         uint256 amountIn = 0.005 ether;

//         vm.prank(WETH_WHALE);
//         IERC20(WETH).transfer(user, amountIn);

//         vm.startPrank(user);
//         IERC20(WETH).approve(address(swapContract), amountIn);

//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 fee, uint256 output) =
//             swapContract.compareQuotes(WETH, DAI, amountIn);

//         console.log("=== Low Liquidity Test - WETH to USDT ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Spread fee:", fee);
//         console.log("Expected output:", output);

//         // Even with low liquidity, should get at least one valid quote
//         bool hasValidQuote = uniQuote > 0 || sushiQuote > 0 || shibaQuote > 0;
//         assertTrue(hasValidQuote, "Should have at least one valid quote");

//         if (output > 0) {
//             uint256 minOut = (output * 90) / 100; // More slippage tolerance for low liquidity

//             uint256 amountOut = swapContract.swapTokens(WETH, DAI, amountIn, minOut, block.timestamp + 600);

//             assertGt(amountOut, 0, "Should receive USDT");
//             console.log("USDT received:", amountOut);
//         }

//         vm.stopPrank();
//     }

//     function testForkDeadlineEnforcement() public {
//         uint256 amountIn = 0.01 ether;

//         vm.prank(WETH_WHALE);
//         IERC20(WETH).transfer(user, amountIn);

//         vm.startPrank(user);
//         IERC20(WETH).approve(address(swapContract), amountIn);

//         // Try to swap with deadline in the past
//         vm.expectRevert("Transaction expired");
//         swapContract.swapTokens(WETH, USDC, amountIn, 0, block.timestamp - 1);

//         vm.stopPrank();
//     }

//     function testForkCompareWithDirectSwap() public {
//         uint256 amountIn = 0.05 ether;

//         // Get quotes from our contract
//         (uint256 ourUniQuote, uint256 ourSushiQuote,,, uint256 ourOutput) =
//             swapContract.compareQuotes(WETH, USDC, amountIn);

//         console.log("=== Comparison with Direct DEX Quotes ===");
//         console.log("Our Uniswap quote:", ourUniQuote);
//         console.log("Our SushiSwap quote:", ourSushiQuote);
//         console.log("Our output (after fees):", ourOutput);

//         // Verify we're getting reasonable quotes (non-zero)
//         assertGt(ourUniQuote, 0, "Should get Uniswap quote");
//         assertGt(ourSushiQuote, 0, "Should get SushiSwap quote");
//         assertGt(ourOutput, 0, "Should have positive output");

//         // Output should be less than best quote (because of our fee)
//         uint256 bestQuote = ourUniQuote > ourSushiQuote ? ourUniQuote : ourSushiQuote;
//         assertLt(ourOutput, bestQuote, "Our output should be less than best quote due to fee");
//     }

//     function testForkSwapETHtoUSDC() public {
//         uint256 contractbalanceStart = address(swapContract).balance;
//         uint256 amountIn = 0.1 ether;

//         vm.startPrank(user);

//         uint256 ethBefore = user.balance;
//         uint256 usdcBefore = IERC20(USDC).balanceOf(user);
//         uint256 feeBefore = IERC20(USDC).balanceOf(feeRecipient);

//         // Get quotes for native to token
//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.compareQuotesNativeToToken(USDC, amountIn);

//         console.log("=== ETH to USDC Swap ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated fee (50% of spread):", estimatedFee);
//         console.log("Estimated output:", estimatedOutput);

//         uint256 minOut = (estimatedOutput * 95) / 100; // 5% slippage tolerance

//         uint256 amountOut = swapContract.swapNativeForTokens{value: amountIn}(USDC, minOut, block.timestamp + 600);

//         vm.stopPrank();

//         uint256 ethAfter = user.balance;
//         uint256 usdcAfter = IERC20(USDC).balanceOf(user);
//         uint256 feeAfter = IERC20(USDC).balanceOf(feeRecipient);

//         assertEq(ethBefore - ethAfter, amountIn, "ETH not spent correctly");
//         assertEq(usdcAfter - usdcBefore, amountOut, "USDC not received correctly");
//         assertGt(amountOut, 0, "Should receive USDC");
//         assertGe(amountOut, minOut, "Should receive at least minOut");

//         uint256 feeCollected = feeAfter - feeBefore;
//         assertGt(feeCollected, 0, "Should collect fees");

//         console.log("USDC received by user:", amountOut);
//         console.log("Fee collected:", feeCollected);
//         console.log("Total output (user + fee):", amountOut + feeCollected);

//         // Verify contract has no leftover tokens or ETH
//         assertEq(IERC20(USDC).balanceOf(address(swapContract)), 0, "Contract should have no USDC left");
//         assertApproxEqAbs(address(swapContract).balance - contractbalanceStart, 0, 10);
//     }

//     function testForkSwapUSDCtoETH() public {
//         uint256 contractbalanceStart = address(swapContract).balance;

//         uint256 amountIn = 200e6; // 200 USDC

//         // Get USDC from whale
//         vm.prank(USDC_WHALE);
//         IERC20(USDC).transfer(user, amountIn);

//         vm.startPrank(user);

//         uint256 ethBefore = user.balance;
//         uint256 usdcBefore = IERC20(USDC).balanceOf(user);
//         uint256 feeRecipientEthBefore = feeRecipient.balance;

//         IERC20(USDC).approve(address(swapContract), amountIn);

//         // Get quotes for token to native
//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.compareQuotesTokenToNative(USDC, amountIn);

//         console.log("=== USDC to ETH Swap ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated fee:", estimatedFee);
//         console.log("Estimated output:", estimatedOutput);

//         uint256 minOut = (estimatedOutput * 95) / 100;

//         uint256 amountOut = swapContract.swapTokensForNative(USDC, amountIn, minOut, block.timestamp + 600);

//         vm.stopPrank();

//         uint256 ethAfter = user.balance;
//         uint256 usdcAfter = IERC20(USDC).balanceOf(user);
//         uint256 feeRecipientEthAfter = feeRecipient.balance;
//         console.log(feeRecipientEthAfter);

//         assertEq(usdcBefore - usdcAfter, amountIn, "USDC not spent correctly");
//         assertEq(ethAfter - ethBefore, amountOut, "ETH not received correctly");
//         assertGt(amountOut, 0, "Should receive ETH");
//         assertGe(amountOut, minOut, "Should receive at least minOut");

//         uint256 feeCollected = feeRecipientEthAfter - feeRecipientEthBefore;
//         assertGt(feeCollected, 0, "Should collect fees in ETH");

//         console.log("ETH received by user:", amountOut);
//         console.log("Fee collected:", feeCollected);
//         console.log("Total output (user + fee):", amountOut + feeCollected);

//         // Verify contract has no leftover tokens or ETH
//         assertEq(IERC20(USDC).balanceOf(address(swapContract)), 0, "Contract should have no USDC left");
//         assertEq(address(swapContract).balance - contractbalanceStart, 0, "Contract should have no ETH left");
//     }

//     function testForkSwapETHtoDAI() public {
//         uint256 contractbalanceStart = address(swapContract).balance;
//         uint256 amountIn = 0.5 ether;

//         vm.startPrank(user);

//         uint256 daiBefore = IERC20(DAI).balanceOf(user);

//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote,, uint256 estimatedOutput) =
//             swapContract.compareQuotesNativeToToken(DAI, amountIn);

//         console.log("=== ETH to DAI Swap ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated output:", estimatedOutput);

//         uint256 minOut = (estimatedOutput * 95) / 100;

//         uint256 amountOut = swapContract.swapNativeForTokens{value: amountIn}(DAI, minOut, block.timestamp + 600);

//         vm.stopPrank();

//         uint256 daiAfter = IERC20(DAI).balanceOf(user);

//         assertEq(daiAfter - daiBefore, amountOut, "DAI not received correctly");
//         assertGt(amountOut, 0, "Should receive DAI");

//         console.log("DAI received:", amountOut);

//         // Verify contract has no leftover tokens
//         assertEq(IERC20(DAI).balanceOf(address(swapContract)), 0, "Contract should have no DAI left");
//         assertEq(address(swapContract).balance - contractbalanceStart, 0, "Contract should have no ETH left");
//     }

//     function testForkSwapDAItoETH() public {
//         uint256 contractbalanceStart = address(swapContract).balance;
//         uint256 amountIn = 1000e18; // 1000 DAI

//         // Get DAI from whale
//         vm.prank(DAI_WHALE);
//         IERC20(DAI).transfer(user, amountIn);

//         vm.startPrank(user);

//         uint256 ethBefore = user.balance;

//         IERC20(DAI).approve(address(swapContract), amountIn);

//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote,, uint256 estimatedOutput) =
//             swapContract.compareQuotesTokenToNative(DAI, amountIn);

//         console.log("=== DAI to ETH Swap ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated output:", estimatedOutput);

//         uint256 minOut = (estimatedOutput * 95) / 100;

//         uint256 amountOut = swapContract.swapTokensForNative(DAI, amountIn, minOut, block.timestamp + 600);

//         vm.stopPrank();

//         uint256 ethAfter = user.balance;

//         assertEq(ethAfter - ethBefore, amountOut, "ETH not received correctly");
//         assertGt(amountOut, 0, "Should receive ETH");

//         console.log("ETH received:", amountOut);

//         // Verify contract has no leftover tokens
//         assertEq(IERC20(DAI).balanceOf(address(swapContract)), 0, "Contract should have no DAI left");
//         assertEq(address(swapContract).balance - contractbalanceStart, 0, "Contract should have no ETH left");
//     }

//     function testForkMultipleNativeSwapsAccumulateFees() public {
//         uint256 amountIn = 0.1 ether;

//         vm.startPrank(user);

//         // Execute 3 ETH->USDC swaps
//         swapContract.swapNativeForTokens{value: amountIn}(USDC, 0, block.timestamp + 600);
//         uint256 fees1 = IERC20(USDC).balanceOf(feeRecipient);

//         swapContract.swapNativeForTokens{value: amountIn}(USDC, 0, block.timestamp + 600);
//         uint256 fees2 = IERC20(USDC).balanceOf(feeRecipient);

//         swapContract.swapNativeForTokens{value: amountIn}(USDC, 0, block.timestamp + 600);
//         uint256 fees3 = IERC20(USDC).balanceOf(feeRecipient);

//         vm.stopPrank();

//         console.log("Fees after native swap 1:", fees1);
//         console.log("Fees after native swap 2:", fees2);
//         console.log("Fees after native swap 3:", fees3);

//         assertGt(fees2, fees1, "Fees should increase after swap 2");
//         assertGt(fees3, fees2, "Fees should increase after swap 3");

//         console.log("Total fees accumulated from native swaps:", fees3);
//     }

//     function testForkNativeSwapSlippageProtection() public {
//         uint256 amountIn = 0.1 ether;

//         vm.startPrank(user);

//         (,,,, uint256 estimatedOutput) = swapContract.compareQuotesNativeToToken(USDC, amountIn);

//         uint256 unrealisticMin = (estimatedOutput * 110) / 100; // Expect 110% - impossible

//         vm.expectRevert("Slippage too high");
//         swapContract.swapNativeForTokens{value: amountIn}(USDC, unrealisticMin, block.timestamp + 600);

//         vm.stopPrank();
//     }

//     function testForkNativeSwapDeadlineEnforcement() public {
//         uint256 amountIn = 0.01 ether;

//         vm.startPrank(user);

//         // Try to swap with deadline in the past
//         vm.expectRevert("Transaction expired");
//         swapContract.swapNativeForTokens{value: amountIn}(USDC, 0, block.timestamp - 1);

//         vm.stopPrank();
//     }

//     function testForkZeroETHAmount() public {
//         vm.startPrank(user);

//         vm.expectRevert("Amount must be > 0");
//         swapContract.swapNativeForTokens{value: 0}(USDC, 0, block.timestamp + 600);

//         vm.stopPrank();
//     }

//     function testGetQuoteForTokenToToken() public {
//         uint256 amountIn = 0.1 ether;

//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.getQuote(WETH, USDC, amountIn);

//         console.log("=== getQuote: WETH to USDC ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated fee:", estimatedFee);
//         console.log("Estimated output:", estimatedOutput);

//         // Should get at least one valid quote
//         bool hasValidQuote = uniQuote > 0 || sushiQuote > 0 || shibaQuote > 0;
//         assertTrue(hasValidQuote, "Should have at least one valid quote");
//         assertGt(estimatedOutput, 0, "Should have positive estimated output");

//         // Estimated output should be less than or equal to best quote
//         uint256 bestQuote = uniQuote > sushiQuote ? uniQuote : sushiQuote;
//         bestQuote = bestQuote > shibaQuote ? bestQuote : shibaQuote;
//         assertLe(estimatedOutput, bestQuote, "Output should not exceed best quote");
//     }

//     function testGetQuoteForNativeToToken() public {
//         uint256 amountIn = 0.1 ether;

//         // Use WETH address for native currency swaps
//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.getQuote(WETH, USDC, amountIn);

//         console.log("=== getQuote: Native (WETH) to USDC ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated fee:", estimatedFee);
//         console.log("Estimated output:", estimatedOutput);

//         bool hasValidQuote = uniQuote > 0 || sushiQuote > 0 || shibaQuote > 0;
//         assertTrue(hasValidQuote, "Should have at least one valid quote");
//         assertGt(estimatedOutput, 0, "Should have positive estimated output");
//     }

//     function testGetQuoteForTokenToNative() public {
//         uint256 amountIn = 200e6; // 200 USDC

//         // Use WETH address for native currency swaps
//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.getQuote(USDC, WETH, amountIn);

//         console.log("=== getQuote: USDC to Native (WETH) ===");
//         console.log("Uniswap quote:", uniQuote);
//         console.log("SushiSwap quote:", sushiQuote);
//         console.log("ShibaSwap quote:", shibaQuote);
//         console.log("Estimated fee:", estimatedFee);
//         console.log("Estimated output:", estimatedOutput);

//         bool hasValidQuote = uniQuote > 0 || sushiQuote > 0 || shibaQuote > 0;
//         assertTrue(hasValidQuote, "Should have at least one valid quote");
//         assertGt(estimatedOutput, 0, "Should have positive estimated output");
//     }

//     function testGetQuoteMatchesActualSwap() public {
//         uint256 amountIn = 0.1 ether;

//         // Get quote
//         (,,,, uint256 estimatedOutput) = swapContract.getQuote(WETH, USDC, amountIn);

//         // Get WETH from whale
//         vm.prank(WETH_WHALE);
//         IERC20(WETH).transfer(user, amountIn);

//         vm.startPrank(user);
//         IERC20(WETH).approve(address(swapContract), amountIn);

//         // Execute actual swap with some slippage tolerance
//         uint256 minOut = (estimatedOutput * 95) / 100;
//         uint256 actualOutput = swapContract.swapTokens(WETH, USDC, amountIn, minOut, block.timestamp + 600);

//         vm.stopPrank();

//         console.log("Estimated output:", estimatedOutput);
//         console.log("Actual output:", actualOutput);

//         // Actual output should be close to estimated (within slippage tolerance)
//         assertGe(actualOutput, minOut, "Actual output should meet minimum");
//         assertApproxEqRel(actualOutput, estimatedOutput, 0.05e18, "Should be within 5% of estimate");
//     }

//     function testGetQuoteRevertsOnZeroAmount() public {
//         vm.expectRevert("Amount must be > 0");
//         swapContract.getQuote(WETH, USDC, 0);
//     }

//     function testGetQuoteRevertsOnSameTokens() public {
//         vm.expectRevert("Tokens must be different");
//         swapContract.getQuote(WETH, WETH, 0.1 ether);
//     }

//     function testGetQuoteFeeCalculation() public {
//         uint256 amountIn = 0.1 ether;

//         (uint256 uniQuote, uint256 sushiQuote, uint256 shibaQuote, uint256 estimatedFee, uint256 estimatedOutput) =
//             swapContract.getQuote(WETH, USDC, amountIn);

//         // Calculate expected fee manually
//         uint256 bestQuote = uniQuote > sushiQuote ? uniQuote : sushiQuote;
//         bestQuote = bestQuote > shibaQuote ? bestQuote : shibaQuote;

//         uint256 worstQuote = uniQuote > 0 ? uniQuote : type(uint256).max;
//         if (sushiQuote > 0 && sushiQuote < worstQuote) worstQuote = sushiQuote;
//         if (shibaQuote > 0 && shibaQuote < worstQuote) worstQuote = shibaQuote;

//         uint256 spread = bestQuote > worstQuote ? bestQuote - worstQuote : 0;
//         uint256 expectedFee = (spread * feeManager.getFeePercentage()) / 100;

//         console.log("Best quote:", bestQuote);
//         console.log("Worst quote:", worstQuote);
//         console.log("Spread:", spread);
//         console.log("Expected fee:", expectedFee);
//         console.log("Actual fee:", estimatedFee);

//         assertEq(estimatedFee, expectedFee, "Fee calculation should match");
//         assertEq(estimatedOutput, bestQuote - estimatedFee, "Output should be best quote minus fee");
//     }

//     function testGetQuoteWithDifferentFeePercentages() public {
//         uint256 amountIn = 0.1 ether;

//         // Get quote with 50% fee
//         (,,, uint256 fee50, uint256 output50) = swapContract.getQuote(WETH, USDC, amountIn);

//         vm.prank(owner);
//         feeManager.setFeePercentage(30);

//         // Get quote with 30% fee
//         (,,, uint256 fee30, uint256 output30) = swapContract.getQuote(WETH, USDC, amountIn);

//         vm.prank(owner);
//         feeManager.setFeePercentage(70);

//         // Get quote with 70% fee
//         (,,, uint256 fee70, uint256 output70) = swapContract.getQuote(WETH, USDC, amountIn);

//         console.log("Fee at 30%:", fee30);
//         console.log("Fee at 50%:", fee50);
//         console.log("Fee at 70%:", fee70);
//         console.log("Output at 30%:", output30);
//         console.log("Output at 50%:", output50);
//         console.log("Output at 70%:", output70);

//         assertLt(fee30, fee50, "30% fee should be less than 50%");
//         assertLt(fee50, fee70, "50% fee should be less than 70%");
//         assertGt(output30, output50, "Higher fee = lower output");
//         assertGt(output50, output70, "Higher fee = lower output");
//     }

//     function testGetQuoteForMultiplePairs() public {
//         uint256 amountIn1 = 0.1 ether;
//         uint256 amountIn2 = 200e6;
//         uint256 amountIn3 = 500e18;

//         (,,,, uint256 output1) = swapContract.getQuote(WETH, USDC, amountIn1);
//         (,,,, uint256 output2) = swapContract.getQuote(USDC, DAI, amountIn2);
//         (,,,, uint256 output3) = swapContract.getQuote(DAI, WETH, amountIn3);

//         console.log("WETH->USDC output:", output1);
//         console.log("USDC->DAI output:", output2);
//         console.log("DAI->WETH output:", output3);

//         assertGt(output1, 0, "WETH->USDC should have output");
//         assertGt(output2, 0, "USDC->DAI should have output");
//         assertGt(output3, 0, "DAI->WETH should have output");
//     }
// }
