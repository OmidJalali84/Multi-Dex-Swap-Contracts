// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "forge-std/Script.sol";
import {FeeManager} from "../src/Management.sol";
import {MultiDEXSwap} from "../src/MultiDexSwap.sol";

contract Deploy is Script {
    function run() external {
        // 1. Start broadcasting transactions
        vm.startBroadcast();

        FeeManager management = new FeeManager();
        MultiDEXSwap mds = new MultiDEXSwap(
            address(management),
            0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24,
            0x1b02dA8Cb0d097eB8D57A175b88c7D8b47997506,
            0x10ED43C718714eb63d5aA57B78B54704E256024E
        );

        // 3. Stop broadcasting
        vm.stopBroadcast();
    }
}
