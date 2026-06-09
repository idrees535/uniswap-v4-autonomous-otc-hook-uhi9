// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {AutonomousOtcOrderBook} from "../../src/infra/AutonomousOtcOrderBook.sol";

contract CreateDemoOrderScript is Script {
    function run() external {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address orderBookAddress = vm.envAddress("ORDERBOOK");
        address taker = vm.envAddress("TAKER");
        address escrowToken = vm.envAddress("ESCROW_TOKEN");
        bool zeroForOne = vm.envBool("ZERO_FOR_ONE");
        uint128 minClip = uint128(vm.envUint("MIN_CLIP"));
        uint128 maxClip = uint128(vm.envUint("MAX_CLIP"));
        uint128 totalInput = uint128(vm.envUint("TOTAL_INPUT"));
        int24 adjustmentBps = int24(int256(vm.envInt("PRICE_ADJUSTMENT_BPS")));
        uint64 expiry = uint64(block.timestamp + vm.envOr("ORDER_TTL", uint256(1 days)));
        uint256 escrowAmount = vm.envOr("ESCROW_AMOUNT", uint256(0));

        AutonomousOtcOrderBook orderBook = AutonomousOtcOrderBook(orderBookAddress);

        vm.startBroadcast(privateKey);
        if (escrowAmount > 0) {
            IERC20(escrowToken).approve(orderBookAddress, escrowAmount);
        }
        uint256 orderId =
            orderBook.createRangeOrder(taker, escrowToken, zeroForOne, minClip, maxClip, totalInput, adjustmentBps, expiry);
        if (escrowAmount > 0) {
            orderBook.fundEscrow(orderId, escrowAmount);
        }
        vm.stopBroadcast();

        console2.log("orderBook", orderBookAddress);
        console2.log("orderId", orderId);
    }
}
