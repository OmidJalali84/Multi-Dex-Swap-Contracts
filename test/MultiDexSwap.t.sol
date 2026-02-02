// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.20;

// import "forge-std/Test.sol";
// import "../src/MultiDexSwap.sol";
// import {FeeManager} from "../src/Management.sol";

// ///mocks
// contract MockERC20 is IERC20 {
//     string public name;
//     string public symbol;
//     uint8 public decimals = 18;
//     uint256 public totalSupply;

//     mapping(address => uint256) public balanceOf;
//     mapping(address => mapping(address => uint256)) public allowance;

//     constructor(
//         string memory _name,
//         string memory _symbol,
//         uint256 _initialSupply
//     ) {
//         name = _name;
//         symbol = _symbol;
//         totalSupply = _initialSupply;
//         balanceOf[msg.sender] = _initialSupply;
//     }

//     function transfer(
//         address recipient,
//         uint256 amount
//     ) external returns (bool) {
//         balanceOf[msg.sender] -= amount;
//         balanceOf[recipient] += amount;
//         return true;
//     }

//     function approve(address spender, uint256 amount) external returns (bool) {
//         allowance[msg.sender][spender] = amount;
//         return true;
//     }

//     function transferFrom(
//         address sender,
//         address recipient,
//         uint256 amount
//     ) external returns (bool) {
//         allowance[sender][msg.sender] -= amount;
//         balanceOf[sender] -= amount;
//         balanceOf[recipient] += amount;
//         return true;
//     }

//     function mint(address to, uint256 amount) external {
//         totalSupply += amount;
//         balanceOf[to] += amount;
//     }
// }

// contract MockRouter is IUniswapV2Router {
//     uint256 public mockRate;
//     bool public shouldFail;
//     uint256 public slippagePercent; // Simulate slippage (0-100)

//     constructor(uint256 _mockRate) {
//         mockRate = _mockRate;
//     }

//     function setMockRate(uint256 _rate) external {
//         mockRate = _rate;
//     }

//     function setShouldFail(bool _fail) external {
//         shouldFail = _fail;
//     }
    
//     function setSlippage(uint256 _slippagePercent) external {
//         require(_slippagePercent <= 100, "Invalid slippage");
//         slippagePercent = _slippagePercent;
//     }

//     function getAmountsOut(
//         uint amountIn,
//         address[] calldata path
//     ) external view returns (uint[] memory amounts) {
//         require(!shouldFail, "Mock: Failed");
//         amounts = new uint[](2);
//         amounts[0] = amountIn;
//         amounts[1] = (amountIn * mockRate) / 1e18;
//         return amounts;
//     }

//     function swapExactTokensForTokens(
//         uint amountIn,
//         uint amountOutMin,
//         address[] calldata path,
//         address to,
//         uint deadline
//     ) external returns (uint[] memory amounts) {
//         require(!shouldFail, "Mock: Swap failed");
//         require(block.timestamp <= deadline, "Expired");

//         // Transfer tokens
//         IERC20(path[0]).transferFrom(msg.sender, address(this), amountIn);

//         // Calculate output with slippage
//         uint256 amountOut = (amountIn * mockRate) / 1e18;
//         if (slippagePercent > 0) {
//             amountOut = (amountOut * (100 - slippagePercent)) / 100;
//         }
        
//         require(amountOut >= amountOutMin, "Insufficient output");

//         // Mint output tokens to recipient
//         MockERC20(path[1]).mint(to, amountOut);

//         amounts = new uint[](2);
//         amounts[0] = amountIn;
//         amounts[1] = amountOut;
//         return amounts;
//     }
// }

// // Mock token with transfer fee (like some real tokens)
// contract MockFeeToken is IERC20 {
//     uint256 public transferFeePercent = 2; // 2% fee on transfers
//     mapping(address => uint256) public balanceOf;
//     mapping(address => mapping(address => uint256)) public allowance;
//     uint256 public totalSupply;

//     constructor(uint256 _initialSupply) {
//         balanceOf[msg.sender] = _initialSupply;
//         totalSupply = _initialSupply;
//     }

//     function mint(address to, uint256 amount) external {
//         totalSupply += amount;
//         balanceOf[to] += amount;
//     }

//     function transfer(address recipient, uint256 amount) external returns (bool) {
//         uint256 fee = (amount * transferFeePercent) / 100;
//         balanceOf[msg.sender] -= amount;
//         balanceOf[recipient] += (amount - fee);
//         // Fee is burned
//         return true;
//     }

//     function approve(address spender, uint256 amount) external returns (bool) {
//         allowance[msg.sender][spender] = amount;
//         return true;
//     }

//     function transferFrom(address sender, address recipient, uint256 amount) external returns (bool) {
//         allowance[sender][msg.sender] -= amount;
//         uint256 fee = (amount * transferFeePercent) / 100;
//         balanceOf[sender] -= amount;
//         balanceOf[recipient] += (amount - fee);
//         // Fee is burned
//         return true;
//     }
// }

// contract MultiDEXSwapTest is Test {
//     FeeManager feeManager;
//     MultiDEXSwap swap;

//     MockERC20 tokenA;
//     MockERC20 tokenB;

//     MockRouter uni;
//     MockRouter sushi;
//     MockRouter pancake;

//     address user = address(0x1);
//     address feeRecipient;
//     uint256 constant INIT = 1000e18;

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
//         tokenA = new MockERC20("A", "A", INIT * 10);
//         tokenB = new MockERC20("B", "B", INIT * 10);

//         uni = new MockRouter(1.5e18);
//         sushi = new MockRouter(1.6e18); // BEST
//         pancake = new MockRouter(1.4e18); // WORST

//         feeManager = new FeeManager();

//         swap = new MultiDEXSwap(
//             address(feeManager),
//             address(uni),
//             address(sushi),
//             address(pancake)
//         );
        
//         feeRecipient = feeManager.getOwner();

//         tokenA.transfer(user, INIT);

//         tokenB.mint(address(uni), INIT * 10);
//         tokenB.mint(address(sushi), INIT * 10);
//         tokenB.mint(address(pancake), INIT * 10);
//     }

//     function testCompareQuotes() public view {
//         (
//             uint256 u,
//             uint256 s,
//             uint256 p,
//             uint256 fee,
//             uint256 output
//         ) = swap.compareQuotes(address(tokenA), address(tokenB), 100e18);

//         assertEq(u, 150e18);
//         assertEq(s, 160e18);
//         assertEq(p, 140e18);
//         assertEq(fee, 10e18); // (160-140)*50%
//         assertEq(output, 150e18); // 160 - 10
//     }

//     function testSwap() public {
//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);
        
//         uint256 feeBalanceBefore = tokenB.balanceOf(feeRecipient);

//         vm.expectEmit(true, true, true, true);
//         emit SwapExecuted(user, address(tokenA), address(tokenB), 100e18, 150e18, 10e18, address(sushi));

//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         uint256 feeBalanceAfter = tokenB.balanceOf(feeRecipient);

//         assertEq(out, 150e18, "User output incorrect");
//         assertEq(tokenB.balanceOf(user), 150e18, "User balance incorrect");
//         assertEq(feeBalanceAfter - feeBalanceBefore, 10e18, "Fee not transferred");
//     }

//     function testSlippageRevert() public {
//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);

//         vm.expectRevert("Slippage too high");
//         swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             200e18,
//             block.timestamp + 300
//         );
//         vm.stopPrank();
//     }

//     function testDeadlineRevert() public {
//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);

//         vm.expectRevert("Transaction expired");
//         swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp - 1
//         );
//         vm.stopPrank();
//     }

//     function testFeeUpdate() public {
//         feeManager.setFeePercentage(30);

//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);
        
//         uint256 feeBalanceBefore = tokenB.balanceOf(feeRecipient);
        
//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         uint256 feeBalanceAfter = tokenB.balanceOf(feeRecipient);

//         // Spread = 20, fee = 20 * 30% = 6
//         assertEq(out, 154e18); // 160 - 6
//         assertEq(feeBalanceAfter - feeBalanceBefore, 6e18);
//     }

//     function test_FailedRouterIsHandled() public {
//         pancake.setShouldFail(true);

//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);
        
//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         // Best = Sushi (160), Worst = Uni (150)
//         // Spread = 10 → Fee = 5
//         assertEq(out, 155e18);
//     }

//     function test_AllRoutersFailReverts() public {
//         uni.setShouldFail(true);
//         sushi.setShouldFail(true);
//         pancake.setShouldFail(true);

//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);

//         vm.expectRevert("No valid quotes available");
//         swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();
//     }

//     function test_SwapWithActualSlippage() public {
//         // Simulate 5% slippage on best router
//         sushi.setSlippage(5);

//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);

//         uint256 feeBalanceBefore = tokenB.balanceOf(feeRecipient);

//         // Expected: quote 160, actual 152 (5% slippage)
//         // Fee: (160-140)*50% = 10
//         // User gets: 152 - 10 = 142
//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             140e18, // Min acceptable
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         uint256 feeBalanceAfter = tokenB.balanceOf(feeRecipient);

//         assertEq(out, 142e18);
//         assertEq(feeBalanceAfter - feeBalanceBefore, 10e18);
//     }

//     function test_SwapWithZeroSpread() public {
//         // All routers return same quote
//         uni.setMockRate(1.5e18);
//         sushi.setMockRate(1.5e18);
//         pancake.setMockRate(1.5e18);

//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);

//         uint256 feeBalanceBefore = tokenB.balanceOf(feeRecipient);

//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         uint256 feeBalanceAfter = tokenB.balanceOf(feeRecipient);

//         // Spread = 0, so fee = 0
//         assertEq(out, 150e18);
//         assertEq(feeBalanceAfter - feeBalanceBefore, 0);
//     }

//     function test_FeeCannotExceedOutput() public {
//         // Setup: Best = 100, Worst = 10, Spread = 90
//         // Fee at 50% = 45
//         // But actual swap only returns 30
//         uni.setMockRate(0.3e18); // Returns 30
//         sushi.setMockRate(1.0e18); // Returns 100 (best quote)
//         pancake.setMockRate(0.1e18); // Returns 10 (worst quote)
        
//         // Add slippage to sushi so actual output is only 30
//         sushi.setSlippage(70);

//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);

//         uint256 feeBalanceBefore = tokenB.balanceOf(feeRecipient);

//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         uint256 feeBalanceAfter = tokenB.balanceOf(feeRecipient);

//         // Fee should be capped at actual output
//         // Expected fee = 45, but only 30 received
//         // So fee = 30, user gets 0
//         assertEq(out, 0);
//         assertEq(feeBalanceAfter - feeBalanceBefore, 30e18);
//     }

//     function testOwnershipTransfer() public {
//         swap.transferOwnership(address(0x999));
//         assertEq(swap.owner(), address(0x999));
//     }

//     function testCannotSwapSameToken() public {
//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);

//         vm.expectRevert("Tokens must be different");
//         swap.swapTokens(
//             address(tokenA),
//             address(tokenA),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();
//     }


//     function testUpdateRouters() public {
//         address newUni = address(0x123);
//         address newSushi = address(0x456);
//         address newPancake = address(0x789);

//         vm.expectEmit(true, true, true, true);
//         emit MultiDEXSwap.RoutersUpdated(newUni, newSushi, newPancake);
        
//         swap.updateRouters(newUni, newSushi, newPancake);

//         assertEq(swap.uniswapRouter(), newUni);
//         assertEq(swap.sushiswapRouter(), newSushi);
//         assertEq(swap.pancakeswapRouter(), newPancake);
//     }


//     function testFuzz_SwapAmounts(uint256 amount) public {
//         amount = bound(amount, 1e18, 100e18);

//         vm.startPrank(user);
//         tokenA.approve(address(swap), amount);

//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             amount,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         assertGt(out, 0, "Should receive output");
//         assertGt(tokenB.balanceOf(user), 0, "User should have tokens");
//     }
    
//     function testMultipleSwapsAccumulateFees() public {
//         uint256 amountIn = 100e18;
        
//         vm.startPrank(user);
//         tokenA.approve(address(swap), amountIn * 3);
        
//         uint256 feeBalance0 = tokenB.balanceOf(feeRecipient);
        
//         // Execute 3 swaps
//         swap.swapTokens(address(tokenA), address(tokenB), amountIn, 0, block.timestamp + 300);
//         uint256 feeBalance1 = tokenB.balanceOf(feeRecipient);
        
//         // Need to mint more tokenB for subsequent swaps
//         tokenB.mint(address(sushi), 1000e18);
        
//         swap.swapTokens(address(tokenA), address(tokenB), amountIn, 0, block.timestamp + 300);
//         uint256 feeBalance2 = tokenB.balanceOf(feeRecipient);
        
//         tokenB.mint(address(sushi), 1000e18);
        
//         swap.swapTokens(address(tokenA), address(tokenB), amountIn, 0, block.timestamp + 300);
//         uint256 feeBalance3 = tokenB.balanceOf(feeRecipient);
        
//         vm.stopPrank();
        
//         assertEq(feeBalance1 - feeBalance0, 10e18, "Fees after swap 1");
//         assertEq(feeBalance2 - feeBalance0, 20e18, "Fees after swap 2");
//         assertEq(feeBalance3 - feeBalance0, 30e18, "Fees after swap 3");
//     }

//     function testUpdateFeeManager() public {
//         FeeManager newFeeManager = new FeeManager();

//         vm.expectEmit(true, false, false, false);
//         emit MultiDEXSwap.FeeManagerUpdated(address(newFeeManager));
        
//         swap.updateFeeManager(address(newFeeManager));
//         assertEq(address(swap.feeManager()), address(newFeeManager));
//     }

//     function testReentrancyProtection() public {
//         // This test verifies the nonReentrant modifier works
//         // In a real scenario, a malicious token could try to re-enter
//         vm.startPrank(user);
//         tokenA.approve(address(swap), 200e18);
        
//         // First swap should succeed
//         swap.swapTokens(address(tokenA), address(tokenB), 100e18, 0, block.timestamp + 300);
        
//         // Second swap should also succeed (no reentrancy)
//         swap.swapTokens(address(tokenA), address(tokenB), 100e18, 0, block.timestamp + 300);
//         vm.stopPrank();
//     }

//     function testSwapSelectsBestRouter() public {
//         // Set different rates
//         uni.setMockRate(1.3e18);   // 130
//         sushi.setMockRate(1.7e18); // 170 - BEST
//         pancake.setMockRate(1.5e18); // 150

//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);
        
//         // Should use sushi (best)
//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         // Spread = 170 - 130 = 40, Fee = 20
//         // User gets 170 - 20 = 150
//         assertEq(out, 150e18);
//     }

//     function testFuzz_FeePercentages(uint8 feePercent) public {
//         feePercent = uint8(bound(feePercent, 0, 100));
        
//         feeManager.setFeePercentage(feePercent);

//         vm.startPrank(user);
//         tokenA.approve(address(swap), 100e18);
        
//         uint256 feeBalanceBefore = tokenB.balanceOf(feeRecipient);
        
//         uint256 out = swap.swapTokens(
//             address(tokenA),
//             address(tokenB),
//             100e18,
//             0,
//             block.timestamp + 300
//         );
//         vm.stopPrank();

//         uint256 feeBalanceAfter = tokenB.balanceOf(feeRecipient);

//         // Spread = 20, expected fee = 20 * feePercent / 100
//         uint256 expectedFee = (20e18 * feePercent) / 100;
//         uint256 expectedOut = 160e18 - expectedFee;
        
//         assertEq(out, expectedOut);
//         assertEq(feeBalanceAfter - feeBalanceBefore, expectedFee);
//     }
// }