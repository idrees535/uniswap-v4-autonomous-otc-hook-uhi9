// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script, console2} from "forge-std/Script.sol";

import {MintableToken} from "../../src/mocks/MintableToken.sol";

contract DeployDemoTokensTestnetScript is Script {
    function run() external {
        require(block.chainid != 31337, "use local script for anvil");

        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(privateKey);
        uint256 initialSupply = vm.envOr("TOKEN_INITIAL_SUPPLY", uint256(10_000_000 ether));

        string memory tokenAName = vm.envOr("TOKEN_A_NAME", string("Sepolia USD Alpha"));
        string memory tokenASymbol = vm.envOr("TOKEN_A_SYMBOL", string("sUSDA"));
        string memory tokenBName = vm.envOr("TOKEN_B_NAME", string("Sepolia USD Beta"));
        string memory tokenBSymbol = vm.envOr("TOKEN_B_SYMBOL", string("sUSDB"));

        vm.startBroadcast(privateKey);
        MintableToken tokenA = new MintableToken(tokenAName, tokenASymbol, initialSupply, deployer);
        MintableToken tokenB = new MintableToken(tokenBName, tokenBSymbol, initialSupply, deployer);
        vm.stopBroadcast();

        console2.log("chainId", block.chainid);
        console2.log("deployer", deployer);
        console2.log("tokenA", address(tokenA));
        console2.log("tokenB", address(tokenB));
        console2.log("initialSupply", initialSupply);
    }
}
