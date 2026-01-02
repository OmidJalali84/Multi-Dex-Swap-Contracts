// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);
    function transfer(address recipient, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

interface IUniswapV2Router {
    function getAmountsOut(uint amountIn, address[] calldata path) external view returns (uint[] memory amounts);
    function swapExactTokensForTokens(
        uint amountIn,
        uint amountOutMin,
        address[] calldata path,
        address to,
        uint deadline
    ) external returns (uint[] memory amounts);
}

contract MultiDEXSwap {
    address public owner;
    uint256 public feePercentage = 2; // 2% fee
    
    // Router addresses - UPDATE THESE FOR YOUR BLOCKCHAIN
    address public uniswapRouter;
    address public sushiswapRouter;
    address public pancakeswapRouter;
    
    // Struct to hold quote information
    struct QuoteInfo {
        uint256 uniswapQuote;
        uint256 sushiswapQuote;
        uint256 pancakeswapQuote;
        uint256 bestQuote;
        address bestRouter;
        string dexName;
    }
    
    // Events
    event SwapExecuted(
        address indexed user,
        address indexed tokenIn,
        address indexed tokenOut,
        uint256 amountIn,
        uint256 amountOut,
        uint256 fee,
        string dex
    );
    
    event FeesWithdrawn(address indexed token, uint256 amount);
    
    constructor(
        address _uniswapRouter,
        address _sushiswapRouter,
        address _pancakeswapRouter
    ) {
        owner = msg.sender;
        uniswapRouter = _uniswapRouter;
        sushiswapRouter = _sushiswapRouter;
        pancakeswapRouter = _pancakeswapRouter;
    }
    
    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }
    
    /**
     * @dev Main swap function that compares prices and executes the best swap
     * @param tokenIn Address of input token
     * @param tokenOut Address of output token
     * @param amountIn Amount of input tokens to swap
     * @param minAmountOut Minimum acceptable output amount (slippage protection)
     */
    function swapTokens(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 minAmountOut
    ) external returns (uint256) {
        require(amountIn > 0, "Amount must be greater than 0");
        require(tokenIn != tokenOut, "Tokens must be different");
        
        // Transfer tokens from user to contract
        require(
            IERC20(tokenIn).transferFrom(msg.sender, address(this), amountIn),
            "Transfer failed"
        );
        
        // Get best quote
        QuoteInfo memory quote = _getBestQuote(tokenIn, tokenOut, amountIn);
        require(quote.bestQuote > 0, "No valid quotes found");
        
        // Calculate expected amount after fee
        uint256 expectedAmountAfterFee = quote.bestQuote - (quote.bestQuote * feePercentage / 100);
        require(expectedAmountAfterFee >= minAmountOut, "Slippage too high");
        
        // Execute swap and process fees
        return _executeSwapAndTransfer(
            tokenIn,
            tokenOut,
            amountIn,
            quote.bestRouter,
            quote.dexName
        );
    }
    
    /**
     * @dev Get quotes from all DEXs and find the best one
     */
    function _getBestQuote(
        address tokenIn,
        address tokenOut,
        uint256 amountIn
    ) internal view returns (QuoteInfo memory quote) {
        address[] memory path = new address[](2);
        path[0] = tokenIn;
        path[1] = tokenOut;
        
        quote.uniswapQuote = _getQuote(uniswapRouter, amountIn, path);
        quote.sushiswapQuote = _getQuote(sushiswapRouter, amountIn, path);
        quote.pancakeswapQuote = _getQuote(pancakeswapRouter, amountIn, path);
        
        (quote.bestQuote, quote.bestRouter, quote.dexName) = _findBestQuote(
            quote.uniswapQuote,
            quote.sushiswapQuote,
            quote.pancakeswapQuote
        );
    }
    
    /**
     * @dev Execute swap and transfer tokens to user
     */
    function _executeSwapAndTransfer(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        address bestRouter,
        string memory dexName
    ) internal returns (uint256) {
        // Approve router
        IERC20(tokenIn).approve(bestRouter, amountIn);
        
        // Build path
        address[] memory path = new address[](2);
        path[0] = tokenIn;
        path[1] = tokenOut;
        
        // Execute swap
        uint256[] memory amounts = IUniswapV2Router(bestRouter).swapExactTokensForTokens(
            amountIn,
            0, // We already checked slippage
            path,
            address(this),
            block.timestamp + 300
        );
        
        uint256 actualAmountOut = amounts[1];
        uint256 fee = (actualAmountOut * feePercentage) / 100;
        uint256 userAmount = actualAmountOut - fee;
        
        // Transfer to user
        require(
            IERC20(tokenOut).transfer(msg.sender, userAmount),
            "Transfer to user failed"
        );
        
        emit SwapExecuted(
            msg.sender,
            tokenIn,
            tokenOut,
            amountIn,
            userAmount,
            fee,
            dexName
        );
        
        return userAmount;
    }
    
    /**
     * @dev Get quote from a specific DEX
     */
    function _getQuote(
        address router,
        uint256 amountIn,
        address[] memory path
    ) internal view returns (uint256) {
        try IUniswapV2Router(router).getAmountsOut(amountIn, path) returns (uint[] memory amounts) {
            return amounts[1];
        } catch {
            return 0;
        }
    }
    
    /**
     * @dev Find the best quote among all DEXs
     */
    function _findBestQuote(
        uint256 uniswapQuote,
        uint256 sushiswapQuote,
        uint256 pancakeswapQuote
    ) internal view returns (uint256 bestQuote, address bestRouter, string memory dexName) {
        bestQuote = uniswapQuote;
        bestRouter = uniswapRouter;
        dexName = "Uniswap";
        
        if (sushiswapQuote > bestQuote) {
            bestQuote = sushiswapQuote;
            bestRouter = sushiswapRouter;
            dexName = "SushiSwap";
        }
        
        if (pancakeswapQuote > bestQuote) {
            bestQuote = pancakeswapQuote;
            bestRouter = pancakeswapRouter;
            dexName = "PancakeSwap";
        }
    }
    
    /**
     * @dev Get price comparison across all DEXs (view function)
     */
    function compareQuotes(
        address tokenIn,
        address tokenOut,
        uint256 amountIn
    ) external view returns (
        uint256 uniswapQuote,
        uint256 sushiswapQuote,
        uint256 pancakeswapQuote,
        string memory bestDex
    ) {
        address[] memory path = new address[](2);
        path[0] = tokenIn;
        path[1] = tokenOut;
        
        uniswapQuote = _getQuote(uniswapRouter, amountIn, path);
        sushiswapQuote = _getQuote(sushiswapRouter, amountIn, path);
        pancakeswapQuote = _getQuote(pancakeswapRouter, amountIn, path);
        
        (, , bestDex) = _findBestQuote(uniswapQuote, sushiswapQuote, pancakeswapQuote);
    }
    
    /**
     * @dev Update fee percentage (only owner)
     */
    function setFeePercentage(uint256 _feePercentage) external onlyOwner {
        require(_feePercentage <= 10, "Fee too high"); // Max 10%
        feePercentage = _feePercentage;
    }
    
    /**
     * @dev Withdraw collected fees (only owner)
     */
    function withdrawFees(address token) external onlyOwner {
        uint256 balance = IERC20(token).balanceOf(address(this));
        require(balance > 0, "No fees to withdraw");
        require(IERC20(token).transfer(owner, balance), "Withdrawal failed");
        
        emit FeesWithdrawn(token, balance);
    }
    
    /**
     * @dev Update router addresses (only owner)
     */
    function updateRouters(
        address _uniswapRouter,
        address _sushiswapRouter,
        address _pancakeswapRouter
    ) external onlyOwner {
        uniswapRouter = _uniswapRouter;
        sushiswapRouter = _sushiswapRouter;
        pancakeswapRouter = _pancakeswapRouter;
    }
    
    /**
     * @dev Transfer ownership
     */
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Invalid address");
        owner = newOwner;
    }
}