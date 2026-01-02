// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/MultiDexSwap.sol";

///mocks
contract MockERC20 is IERC20 {
    string public name;
    string public symbol;
    uint8 public decimals = 18;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    constructor(
        string memory _name,
        string memory _symbol,
        uint256 _initialSupply
    ) {
        name = _name;
        symbol = _symbol;
        totalSupply = _initialSupply;
        balanceOf[msg.sender] = _initialSupply;
    }

    function transfer(
        address recipient,
        uint256 amount
    ) external returns (bool) {
        balanceOf[msg.sender] -= amount;
        balanceOf[recipient] += amount;
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transferFrom(
        address sender,
        address recipient,
        uint256 amount
    ) external returns (bool) {
        allowance[sender][msg.sender] -= amount;
        balanceOf[sender] -= amount;
        balanceOf[recipient] += amount;
        return true;
    }

    function mint(address to, uint256 amount) external {
        totalSupply += amount;
        balanceOf[to] += amount;
    }
}

contract MockRouter is IUniswapV2Router {
    uint256 public mockRate;
    bool public shouldFail;

    constructor(uint256 _mockRate) {
        mockRate = _mockRate;
    }

    function setMockRate(uint256 _rate) external {
        mockRate = _rate;
    }

    function setShouldFail(bool _fail) external {
        shouldFail = _fail;
    }

    function getAmountsOut(
        uint amountIn,
        address[] calldata path
    ) external view returns (uint[] memory amounts) {
        require(!shouldFail, "Mock: Failed");
        amounts = new uint[](2);
        amounts[0] = amountIn;
        amounts[1] = (amountIn * mockRate) / 1e18; // mockRate is in 1e18 precision
        return amounts;
    }

    function swapExactTokensForTokens(
        uint amountIn,
        uint amountOutMin,
        address[] calldata path,
        address to,
        uint deadline
    ) external returns (uint[] memory amounts) {
        require(!shouldFail, "Mock: Swap failed");
        require(block.timestamp <= deadline, "Expired");

        // Transfer tokens
        IERC20(path[0]).transferFrom(msg.sender, address(this), amountIn);

        uint256 amountOut = (amountIn * mockRate) / 1e18;
        require(amountOut >= amountOutMin, "Insufficient output");

        // Mint output tokens to recipient
        MockERC20(path[1]).mint(to, amountOut);

        amounts = new uint[](2);
        amounts[0] = amountIn;
        amounts[1] = amountOut;
        return amounts;
    }
}

contract MultiDEXSwapTest is Test {
    MultiDEXSwap public swapContract;
    MockERC20 public tokenA;
    MockERC20 public tokenB;
    MockRouter public uniswapRouter;
    MockRouter public sushiswapRouter;
    MockRouter public pancakeswapRouter;

    address public owner;
    address public user;

    uint256 constant INITIAL_BALANCE = 1000e18;

    function setUp() public {
        owner = address(this);
        user = address(0x1);

        // Deploy mock tokens
        tokenA = new MockERC20("Token A", "TKA", INITIAL_BALANCE * 10);
        tokenB = new MockERC20("Token B", "TKB", INITIAL_BALANCE * 10);

        // Deploy mock routers with different rates
        // Uniswap: 1 TKA = 1.5 TKB (1.5e18)
        uniswapRouter = new MockRouter(1.5e18);

        // SushiSwap: 1 TKA = 1.6 TKB (1.6e18) - BEST RATE
        sushiswapRouter = new MockRouter(1.6e18);

        // PancakeSwap: 1 TKA = 1.4 TKB (1.4e18)
        pancakeswapRouter = new MockRouter(1.4e18);

        // Deploy swap contract
        swapContract = new MultiDEXSwap(
            address(uniswapRouter),
            address(sushiswapRouter),
            address(pancakeswapRouter)
        );

        // Setup user with tokens
        tokenA.transfer(user, INITIAL_BALANCE);

        // Mint tokens to routers for swapping
        tokenB.mint(address(uniswapRouter), INITIAL_BALANCE * 10);
        tokenB.mint(address(sushiswapRouter), INITIAL_BALANCE * 10);
        tokenB.mint(address(pancakeswapRouter), INITIAL_BALANCE * 10);
    }

    function testCompareQuotes() public view {
        uint256 amountIn = 100e18;

        (
            uint256 uniQuote,
            uint256 sushiQuote,
            uint256 pancakeQuote,
            string memory bestDex
        ) = swapContract.compareQuotes(
                address(tokenA),
                address(tokenB),
                amountIn
            );

        assertEq(uniQuote, 150e18, "Uniswap quote incorrect");
        assertEq(sushiQuote, 160e18, "SushiSwap quote incorrect");
        assertEq(pancakeQuote, 140e18, "PancakeSwap quote incorrect");
        assertEq(bestDex, "SushiSwap", "Best DEX should be SushiSwap");
    }

    function testSwapTokens() public {
        uint256 amountIn = 100e18;

        // Setup: user approves contract
        vm.startPrank(user);
        tokenA.approve(address(swapContract), amountIn);

        uint256 userBalanceBefore = tokenB.balanceOf(user);

        // Execute swap
        uint256 amountOut = swapContract.swapTokens(
            address(tokenA),
            address(tokenB),
            amountIn,
            0 // min amount out (no slippage protection for test)
        );

        vm.stopPrank();

        // SushiSwap rate is 1.6, so 100 TKA = 160 TKB
        // Fee is 2%, so user gets 98% of 160 = 156.8 TKB
        uint256 expectedOutput = 156.8e18;

        assertEq(amountOut, expectedOutput, "Incorrect output amount");
        assertEq(
            tokenB.balanceOf(user),
            userBalanceBefore + expectedOutput,
            "User didn't receive tokens"
        );
        assertEq(
            tokenA.balanceOf(user),
            INITIAL_BALANCE - amountIn,
            "User tokens not deducted"
        );
    }

    function testFeeCollection() public {
        uint256 amountIn = 100e18;

        vm.startPrank(user);
        tokenA.approve(address(swapContract), amountIn);
        swapContract.swapTokens(address(tokenA), address(tokenB), amountIn, 0);
        vm.stopPrank();

        // Fee should be 2% of 160 TKB = 3.2 TKB
        uint256 expectedFee = 3.2e18;
        uint256 contractBalance = tokenB.balanceOf(address(swapContract));

        assertEq(contractBalance, expectedFee, "Fee not collected correctly");
    }

    function testWithdrawFees() public {
        uint256 amountIn = 100e18;

        // Execute swap to generate fees
        vm.startPrank(user);
        tokenA.approve(address(swapContract), amountIn);
        swapContract.swapTokens(address(tokenA), address(tokenB), amountIn, 0);
        vm.stopPrank();

        uint256 ownerBalanceBefore = tokenB.balanceOf(owner);
        uint256 expectedFee = 3.2e18;

        // Withdraw fees
        swapContract.withdrawFees(address(tokenB));

        assertEq(
            tokenB.balanceOf(owner),
            ownerBalanceBefore + expectedFee,
            "Fees not withdrawn"
        );
        assertEq(
            tokenB.balanceOf(address(swapContract)),
            0,
            "Contract still has balance"
        );
    }

    function testSlippageProtection() public {
        uint256 amountIn = 100e18;
        uint256 minAmountOut = 200e18; // Unrealistic expectation

        vm.startPrank(user);
        tokenA.approve(address(swapContract), amountIn);

        vm.expectRevert("Slippage too high");
        swapContract.swapTokens(
            address(tokenA),
            address(tokenB),
            amountIn,
            minAmountOut
        );

        vm.stopPrank();
    }

    function testUpdateRouters() public {
        address newRouter = address(0x999);
        swapContract.updateRouters(newRouter, newRouter, newRouter);

        assertEq(
            swapContract.uniswapRouter(),
            newRouter,
            "Uniswap router not updated"
        );
        assertEq(
            swapContract.sushiswapRouter(),
            newRouter,
            "SushiSwap router not updated"
        );
        assertEq(
            swapContract.pancakeswapRouter(),
            newRouter,
            "PancakeSwap router not updated"
        );
    }

    function testTransferOwnership() public {
        address newOwner = address(0x888);
        swapContract.transferOwnership(newOwner);
        assertEq(swapContract.owner(), newOwner, "Ownership not transferred");
    }

    function testCannotSwapSameTokens() public {
        vm.startPrank(user);
        tokenA.approve(address(swapContract), 100e18);

        vm.expectRevert("Tokens must be different");
        swapContract.swapTokens(address(tokenA), address(tokenA), 100e18, 0);

        vm.stopPrank();
    }

    function testHandlesFailedRouter() public {
        // Make one router fail
        pancakeswapRouter.setShouldFail(true);

        uint256 amountIn = 100e18;

        vm.startPrank(user);
        tokenA.approve(address(swapContract), amountIn);

        // Should still work with other routers
        uint256 amountOut = swapContract.swapTokens(
            address(tokenA),
            address(tokenB),
            amountIn,
            0
        );

        vm.stopPrank();

        // Should use SushiSwap (best of remaining)
        assertGt(amountOut, 0, "Swap should succeed with working routers");
    }

    function testMultipleSwaps() public {
        uint256 amountIn = 50e18;

        vm.startPrank(user);
        tokenA.approve(address(swapContract), amountIn * 2);

        // First swap
        uint256 amountOut1 = swapContract.swapTokens(
            address(tokenA),
            address(tokenB),
            amountIn,
            0
        );

        // Second swap
        uint256 amountOut2 = swapContract.swapTokens(
            address(tokenA),
            address(tokenB),
            amountIn,
            0
        );

        vm.stopPrank();

        assertEq(amountOut1, amountOut2, "Swap amounts should be consistent");
    }
}
