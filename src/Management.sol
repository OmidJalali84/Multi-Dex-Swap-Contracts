//SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);
    function transfer(address recipient, uint256 amount) external returns (bool);
    function approve(address spender, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract FeeManager {
    address internal owner;
    uint256 public feePercentage = 100; // 1% of the spread between best and worst
    

    event FeePercentageUpdated(uint256 newPercentage);
    
    constructor() {
        owner = msg.sender;
    }
    
    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }
    
    
    /**
     * @dev Update fee percentage (percentage of spread to take)
     */
    function setFeePercentage(uint256 _feePercentage) external onlyOwner {
        require(_feePercentage <= 10000, "Fee must be <= 100%");
        feePercentage = _feePercentage;
        emit FeePercentageUpdated(_feePercentage);
    }
    
    /**
     * @dev Get current fee percentage
     */
    function getFeePercentage() external view returns (uint256) {
        return feePercentage;
    }
    
  
    /**
     * @dev Transfer ownership
     */
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Invalid address");
        owner = newOwner;
    }

    /**
     * @dev get owner addresss
     */
    function getOwner()external view returns(address){
        return owner;
    }
}