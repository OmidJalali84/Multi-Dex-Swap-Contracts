// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);
    function transfer(address recipient, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

interface IUniswapV2Router {
    function getAmountsOut(uint256 amountIn, address[] calldata path) external view returns (uint256[] memory amounts);
    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);
    function swapExactETHForTokens(uint256 amountOutMin, address[] calldata path, address to, uint256 deadline)
        external
        payable
        returns (uint256[] memory amounts);
    function swapExactTokensForETH(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);
    function WETH() external view returns (address);
}

interface IFeeManager {
    // getFeePercentage() should return basis points (e.g. 100 = 1%, 50 = 0.5%, 250 = 2.5%)
    function getFeePercentage() external view returns (uint256);
    function getOwner() external view returns (address);
}

/**
 * @title MultiDEXSwap
 * @dev Compares quotes and executes swaps on the best DEX
 * @notice Supports token-to-token, native-to-token, and token-to-native swaps
 * @notice Fee is a fixed percentage of the output amount (basis points: 100 = 1%)
 */
contract MultiDEXSwap {
    address public owner;
    IFeeManager public feeManager;

    // Router addresses
    address public uniswapRouter;
    address public sushiswapRouter;
    address public pancakeswapRouter;

    // Reentrancy guard
    uint256 private _locked = 1;

    struct QuoteInfo {
        uint256 uniswapQuote;
        uint256 sushiswapQuote;
        uint256 pancakeswapQuote;
        uint256 bestQuote;
        address bestRouter;
    }

    event SwapExecuted(
        address indexed user,
        address indexed tokenIn,
        address indexed tokenOut,
        uint256 amountIn,
        uint256 amountOut,
        uint256 fee,
        address router
    );

    event NativeSwapExecuted(
        address indexed user,
        address indexed token,
        uint256 amountIn,
        uint256 amountOut,
        uint256 fee,
        address router,
        bool isNativeToToken
    );

    event RoutersUpdated(address uniswapRouter, address sushiswapRouter, address pancakeswapRouter);

    event FeeManagerUpdated(address indexed newFeeManager);

    modifier nonReentrant() {
        require(_locked == 1, "Reentrancy detected");
        _locked = 2;
        _;
        _locked = 1;
    }

    constructor(address _feeManager, address _uniswapRouter, address _sushiswapRouter, address _pancakeswapRouter) {
        require(_feeManager != address(0), "Invalid fee manager");
        require(_uniswapRouter != address(0), "Invalid uniswap router");
        require(_sushiswapRouter != address(0), "Invalid sushiswap router");
        require(_pancakeswapRouter != address(0), "Invalid pancakeswap router");

        feeManager = IFeeManager(_feeManager);
        uniswapRouter = _uniswapRouter;
        sushiswapRouter = _sushiswapRouter;
        pancakeswapRouter = _pancakeswapRouter;
    }

    /**
     * @dev Main swap function for token-to-token swaps
     * @param tokenIn Token to swap from
     * @param tokenOut Token to swap to
     * @param amountIn Amount to swap
     * @param minAmountOut Minimum amount to receive (after fees)
     * @param deadline Transaction deadline
     */
    function swapTokens(address tokenIn, address tokenOut, uint256 amountIn, uint256 minAmountOut, uint256 deadline)
        external
        nonReentrant
        returns (uint256)
    {
        require(amountIn > 0, "Amount must be > 0");
        require(tokenIn != tokenOut, "Tokens must be different");
        require(block.timestamp <= deadline, "Transaction expired");

        // Transfer tokens from user
        require(IERC20(tokenIn).transferFrom(msg.sender, address(this), amountIn), "Transfer failed");

        // Get quotes to find best router
        QuoteInfo memory quote = _getBestQuote(tokenIn, tokenOut, amountIn);
        require(quote.bestQuote > 0, "No valid quotes");
        require(quote.bestRouter != address(0), "No valid router");

        // Execute swap and distribute
        return _executeSwapAndDistribute(tokenIn, tokenOut, amountIn, minAmountOut, quote, deadline);
    }

    /**
     * @dev Swap native currency (ETH/BNB) for tokens
     */
    function swapNativeForTokens(address tokenOut, uint256 minAmountOut, uint256 deadline)
        external
        payable
        nonReentrant
        returns (uint256)
    {
        require(msg.value > 0, "Amount must be > 0");
        require(block.timestamp <= deadline, "Transaction expired");

        // Get WETH address from router
        address weth = IUniswapV2Router(uniswapRouter).WETH();

        // Get quotes to find best router
        QuoteInfo memory quote = _getBestQuote(weth, tokenOut, msg.value);
        require(quote.bestQuote > 0, "No valid quotes");
        require(quote.bestRouter != address(0), "No valid router");

        // Execute swap
        return _executeNativeToTokenSwap(tokenOut, msg.value, minAmountOut, quote, deadline);
    }

    /**
     * @dev Swap tokens for native currency (ETH/BNB)
     */
    function swapTokensForNative(address tokenIn, uint256 amountIn, uint256 minAmountOut, uint256 deadline)
        external
        nonReentrant
        returns (uint256)
    {
        require(amountIn > 0, "Amount must be > 0");
        require(block.timestamp <= deadline, "Transaction expired");

        // Transfer tokens from user
        require(IERC20(tokenIn).transferFrom(msg.sender, address(this), amountIn), "Transfer failed");

        // Get WETH address from router
        address weth = IUniswapV2Router(uniswapRouter).WETH();

        // Get quotes to find best router
        QuoteInfo memory quote = _getBestQuote(tokenIn, weth, amountIn);
        require(quote.bestQuote > 0, "No valid quotes");
        require(quote.bestRouter != address(0), "No valid router");

        // Execute swap
        return _executeTokenToNativeSwap(tokenIn, amountIn, minAmountOut, quote, deadline);
    }

    /**
     * @dev Execute native to token swap
     */
    function _executeNativeToTokenSwap(
        address tokenOut,
        uint256 amountIn,
        uint256 minAmountOut,
        QuoteInfo memory quote,
        uint256 deadline
    ) internal returns (uint256) {
        address weth = IUniswapV2Router(quote.bestRouter).WETH();

        // Execute swap
        address[] memory path = new address[](2);
        path[0] = weth;
        path[1] = tokenOut;

        IUniswapV2Router(quote.bestRouter).swapExactETHForTokens{value: amountIn}(0, path, address(this), deadline);

        // Calculate actual output
        uint256 actualAmountOut = IERC20(tokenOut).balanceOf(address(this));
        require(actualAmountOut > 0, "Swap failed - no tokens received");

        // Calculate fixed fee: feePercentage is in basis points (100 = 1%)
        uint256 fee = (actualAmountOut * feeManager.getFeePercentage()) / 10000;
        if (fee > actualAmountOut) {
            fee = actualAmountOut;
        }

        uint256 userAmount = actualAmountOut - fee;
        require(userAmount >= minAmountOut, "Slippage too high");

        // Transfer to user
        require(IERC20(tokenOut).transfer(msg.sender, userAmount), "Transfer to user failed");

        // Transfer fees to owner
        if (fee > 0) {
            require(IERC20(tokenOut).transfer(feeManager.getOwner(), fee), "Fee transfer failed");
        }

        emit NativeSwapExecuted(msg.sender, tokenOut, amountIn, userAmount, fee, quote.bestRouter, true);

        return userAmount;
    }

    /**
     * @dev Execute token to native swap
     */
    function _executeTokenToNativeSwap(
        address tokenIn,
        uint256 amountIn,
        uint256 minAmountOut,
        QuoteInfo memory quote,
        uint256 deadline
    ) internal returns (uint256) {
        address weth = IUniswapV2Router(quote.bestRouter).WETH();

        // Approve and execute swap
        IERC20(tokenIn).approve(quote.bestRouter, 0);
        IERC20(tokenIn).approve(quote.bestRouter, amountIn);

        address[] memory path = new address[](2);
        path[0] = tokenIn;
        path[1] = weth;

        uint256 balanceBefore = address(this).balance;

        IUniswapV2Router(quote.bestRouter).swapExactTokensForETH(amountIn, 0, path, address(this), deadline);

        // Calculate actual output
        uint256 actualAmountOut = address(this).balance - balanceBefore;
        require(actualAmountOut > 0, "Swap failed - no native currency received");

        // Calculate fixed fee: feePercentage is in basis points (100 = 1%)
        uint256 fee = (actualAmountOut * feeManager.getFeePercentage()) / 10000;
        if (fee > actualAmountOut) {
            fee = actualAmountOut;
        }

        uint256 userAmount = actualAmountOut - fee;
        require(userAmount >= minAmountOut, "Slippage too high");

        // Transfer to user
        (bool successUser,) = msg.sender.call{value: userAmount}("");
        require(successUser, "Transfer to user failed");

        // Transfer fees to owner
        if (fee > 0) {
            (bool successOwner,) = feeManager.getOwner().call{value: fee}("");
            require(successOwner, "Fee transfer failed");
        }

        emit NativeSwapExecuted(msg.sender, tokenIn, amountIn, userAmount, fee, quote.bestRouter, false);

        return userAmount;
    }

    /**
     * @dev Execute swap and transfer fees directly to owner
     */
    function _executeSwapAndDistribute(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 minAmountOut,
        QuoteInfo memory quote,
        uint256 deadline
    ) internal returns (uint256) {
        // Approve and execute swap
        {
            IERC20(tokenIn).approve(quote.bestRouter, 0);
            IERC20(tokenIn).approve(quote.bestRouter, amountIn);

            address[] memory path = new address[](2);
            path[0] = tokenIn;
            path[1] = tokenOut;

            IUniswapV2Router(quote.bestRouter).swapExactTokensForTokens(amountIn, 0, path, address(this), deadline);
        }

        // Calculate actual output
        uint256 actualAmountOut = IERC20(tokenOut).balanceOf(address(this));
        require(actualAmountOut > 0, "Swap failed - no tokens received");

        // Calculate fixed fee: feePercentage is in basis points (100 = 1%)
        uint256 fee = (actualAmountOut * feeManager.getFeePercentage()) / 10000;
        if (fee > actualAmountOut) {
            fee = actualAmountOut;
        }

        uint256 userAmount = actualAmountOut - fee;
        require(userAmount >= minAmountOut, "Slippage too high");

        // Transfer to user
        require(IERC20(tokenOut).transfer(msg.sender, userAmount), "Transfer to user failed");

        // Transfer fees to owner
        if (fee > 0) {
            require(IERC20(tokenOut).transfer(feeManager.getOwner(), fee), "Fee transfer failed");
        }

        emit SwapExecuted(msg.sender, tokenIn, tokenOut, amountIn, userAmount, fee, quote.bestRouter);

        return userAmount;
    }

    /**
     * @dev Get best quote from all DEXs
     */
    function _getBestQuote(address tokenIn, address tokenOut, uint256 amountIn)
        internal
        view
        returns (QuoteInfo memory quote)
    {
        address[] memory path = new address[](2);
        path[0] = tokenIn;
        path[1] = tokenOut;

        quote.uniswapQuote = _getQuote(uniswapRouter, amountIn, path);
        quote.sushiswapQuote = _getQuote(sushiswapRouter, amountIn, path);
        quote.pancakeswapQuote = _getQuote(pancakeswapRouter, amountIn, path);

        (quote.bestQuote, quote.bestRouter) =
            _findBestQuote(quote.uniswapQuote, quote.sushiswapQuote, quote.pancakeswapQuote);
    }

    /**
     * @dev Get quote from specific DEX
     */
    function _getQuote(address router, uint256 amountIn, address[] memory path) internal view returns (uint256) {
        try IUniswapV2Router(router).getAmountsOut(amountIn, path) returns (uint256[] memory amounts) {
            return amounts[1];
        } catch {
            return 0;
        }
    }

    /**
     * @dev Find best quote across all DEXs
     */
    function _findBestQuote(uint256 uniswapQuote, uint256 sushiswapQuote, uint256 pancakeswapQuote)
        internal
        view
        returns (uint256 bestQuote, address bestRouter)
    {
        // Collect all non-zero quotes
        uint256[] memory quotes = new uint256[](3);
        address[] memory routers = new address[](3);
        uint256 validCount = 0;

        if (uniswapQuote > 0) {
            quotes[validCount] = uniswapQuote;
            routers[validCount] = uniswapRouter;
            validCount++;
        }
        if (sushiswapQuote > 0) {
            quotes[validCount] = sushiswapQuote;
            routers[validCount] = sushiswapRouter;
            validCount++;
        }
        if (pancakeswapQuote > 0) {
            quotes[validCount] = pancakeswapQuote;
            routers[validCount] = pancakeswapRouter;
            validCount++;
        }

        require(validCount > 0, "No valid quotes available");

        // Initialize with first valid quote
        bestQuote = quotes[0];
        bestRouter = routers[0];

        // Find best
        for (uint256 i = 1; i < validCount; i++) {
            if (quotes[i] > bestQuote) {
                bestQuote = quotes[i];
                bestRouter = routers[i];
            }
        }
    }

    /**
     * @dev Compare quotes for token-to-token swap
     * @notice estimatedFee is based on basis points (100 = 1%)
     */
    function compareQuotes(address tokenIn, address tokenOut, uint256 amountIn)
        external
        view
        returns (
            uint256 uniswapQuote,
            uint256 sushiswapQuote,
            uint256 pancakeswapQuote,
            uint256 estimatedFee,
            uint256 estimatedOutput
        )
    {
        address[] memory path = new address[](2);
        path[0] = tokenIn;
        path[1] = tokenOut;

        uniswapQuote = _getQuote(uniswapRouter, amountIn, path);
        sushiswapQuote = _getQuote(sushiswapRouter, amountIn, path);
        pancakeswapQuote = _getQuote(pancakeswapRouter, amountIn, path);

        (uint256 best,) = _findBestQuote(uniswapQuote, sushiswapQuote, pancakeswapQuote);

        estimatedFee = (best * feeManager.getFeePercentage()) / 10000;
        estimatedOutput = best > estimatedFee ? best - estimatedFee : 0;
    }

    /**
     * @dev Compare quotes for native-to-token swap
     * @notice estimatedFee is based on basis points (100 = 1%)
     */
    function compareQuotesNativeToToken(address tokenOut, uint256 amountIn)
        external
        view
        returns (
            uint256 uniswapQuote,
            uint256 sushiswapQuote,
            uint256 pancakeswapQuote,
            uint256 estimatedFee,
            uint256 estimatedOutput
        )
    {
        address weth = IUniswapV2Router(uniswapRouter).WETH();

        address[] memory path = new address[](2);
        path[0] = weth;
        path[1] = tokenOut;

        uniswapQuote = _getQuote(uniswapRouter, amountIn, path);
        sushiswapQuote = _getQuote(sushiswapRouter, amountIn, path);
        pancakeswapQuote = _getQuote(pancakeswapRouter, amountIn, path);

        (uint256 best,) = _findBestQuote(uniswapQuote, sushiswapQuote, pancakeswapQuote);

        estimatedFee = (best * feeManager.getFeePercentage()) / 10000;
        estimatedOutput = best > estimatedFee ? best - estimatedFee : 0;
    }

    /**
     * @dev Compare quotes for token-to-native swap
     * @notice estimatedFee is based on basis points (100 = 1%)
     */
    function compareQuotesTokenToNative(address tokenIn, uint256 amountIn)
        external
        view
        returns (
            uint256 uniswapQuote,
            uint256 sushiswapQuote,
            uint256 pancakeswapQuote,
            uint256 estimatedFee,
            uint256 estimatedOutput
        )
    {
        address weth = IUniswapV2Router(uniswapRouter).WETH();

        address[] memory path = new address[](2);
        path[0] = tokenIn;
        path[1] = weth;

        uniswapQuote = _getQuote(uniswapRouter, amountIn, path);
        sushiswapQuote = _getQuote(sushiswapRouter, amountIn, path);
        pancakeswapQuote = _getQuote(pancakeswapRouter, amountIn, path);

        (uint256 best,) = _findBestQuote(uniswapQuote, sushiswapQuote, pancakeswapQuote);

        estimatedFee = (best * feeManager.getFeePercentage()) / 10000;
        estimatedOutput = best > estimatedFee ? best - estimatedFee : 0;
    }

    /**
     * @dev Receive function to accept native currency
     */
    receive() external payable {}
}
