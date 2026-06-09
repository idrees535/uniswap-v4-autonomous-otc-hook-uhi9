// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {Test} from "forge-std/Test.sol";

import {AutonomousOtcOrderBook} from "../src/infra/AutonomousOtcOrderBook.sol";

contract AutonomousOtcOrderBookTest is Test {
    AutonomousOtcOrderBook internal orderBook;
    MockERC20 internal escrowToken;

    address internal admin = address(this);
    address internal executor = address(0xE1);
    address internal maker = address(0xCAFE);
    address internal trader = address(0xB0B);

    function setUp() public {
        orderBook = new AutonomousOtcOrderBook(admin, executor);
        escrowToken = new MockERC20("Escrow", "ESC", 18);
        escrowToken.mint(maker, 100 ether);
    }

    function testMakerCanCreateCancelAndFundOrder() public {
        vm.startPrank(maker);
        escrowToken.approve(address(orderBook), type(uint256).max);
        uint256 orderId =
            orderBook.createRangeOrder(trader, address(escrowToken), true, 5 ether, 10 ether, 12 ether, -300, uint64(block.timestamp + 1 days));
        orderBook.fundEscrow(orderId, 4 ether);
        orderBook.cancelOrder(orderId);
        vm.stopPrank();

        AutonomousOtcOrderBook.RangeOrder memory order = orderBook.getOrder(orderId);
        assertEq(order.maker, maker);
        assertEq(order.remainingInput, 12 ether);
        assertFalse(order.active);
        assertEq(escrowToken.balanceOf(address(orderBook)), 4 ether);
    }

    function testUnauthorizedUsersCannotSetExecutorOrFundOthersOrder() public {
        vm.prank(maker);
        uint256 orderId =
            orderBook.createRangeOrder(trader, address(escrowToken), true, 5 ether, 10 ether, 12 ether, -300, uint64(block.timestamp + 1 days));

        vm.expectRevert();
        vm.prank(trader);
        orderBook.setExecutor(address(0xF00D));

        vm.expectRevert();
        vm.prank(trader);
        orderBook.fundEscrow(orderId, 1 ether);
    }
}
