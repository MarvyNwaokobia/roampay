// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC1967Proxy} from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {TravelAgentWallet} from "../src/TravelAgentWallet.sol";
import {MockERC20} from "../src/mocks/MockERC20.sol";
import {MockRouter} from "../src/mocks/MockRouter.sol";
import {MockCreditModule} from "../src/mocks/MockCreditModule.sol";

contract TravelAgentWalletTest is Test {
    uint256 internal constant ONE = 1e18;
    uint256 internal constant DAY = 1 days;

    address internal owner = makeAddr("owner");
    address internal agent = makeAddr("agent");
    address internal other = makeAddr("other");
    address internal recipient = makeAddr("recipient");

    TravelAgentWallet internal wallet;
    MockERC20 internal usdm;
    MockERC20 internal kesm;
    MockRouter internal router;

    function setUp() public {
        TravelAgentWallet implementation = new TravelAgentWallet();
        bytes memory initData = abi.encodeCall(TravelAgentWallet.initialize, (owner, agent));
        ERC1967Proxy proxy = new ERC1967Proxy(address(implementation), initData);
        wallet = TravelAgentWallet(address(proxy));

        usdm = new MockERC20("USDm", "USDm");
        kesm = new MockERC20("KESm", "KESm");
        router = new MockRouter();
    }

    function _fundWallet(MockERC20 token, uint256 amount) internal {
        token.mint(owner, amount);
        vm.prank(owner);
        token.approve(address(wallet), amount);
        vm.prank(owner);
        wallet.deposit(address(token), amount);
    }

    /* ------------------------------------------------------------------ */
    /* deposit                                                              */
    /* ------------------------------------------------------------------ */

    function test_Deposit_TransfersTokensAndEmits() public {
        uint256 amount = ONE * 100;
        usdm.mint(owner, amount);

        vm.prank(owner);
        usdm.approve(address(wallet), amount);

        vm.expectEmit(true, true, false, true);
        emit TravelAgentWallet.Deposited(owner, address(usdm), amount);

        vm.prank(owner);
        wallet.deposit(address(usdm), amount);

        assertEq(usdm.balanceOf(address(wallet)), amount);
    }

    /* ------------------------------------------------------------------ */
    /* withdraw                                                             */
    /* ------------------------------------------------------------------ */

    function test_Withdraw_OwnerCanWithdraw() public {
        uint256 amount = ONE * 100;
        _fundWallet(usdm, amount);

        vm.prank(owner);
        wallet.withdraw(address(usdm), amount, other);

        assertEq(usdm.balanceOf(other), amount);
    }

    function test_Withdraw_RevertsForNonOwner() public {
        uint256 amount = ONE * 100;
        _fundWallet(usdm, amount);

        vm.prank(other);
        vm.expectRevert(TravelAgentWallet.NotOwner.selector);
        wallet.withdraw(address(usdm), amount, other);
    }

    /* ------------------------------------------------------------------ */
    /* admin setters                                                        */
    /* ------------------------------------------------------------------ */

    function test_AdminSetters_RevertForNonOwner() public {
        vm.startPrank(other);

        vm.expectRevert(TravelAgentWallet.NotOwner.selector);
        wallet.setAgent(other);

        vm.expectRevert(TravelAgentWallet.NotOwner.selector);
        wallet.setRouterAllowed(address(router), true);

        vm.expectRevert(TravelAgentWallet.NotOwner.selector);
        wallet.setDailyLimit(address(usdm), ONE);

        vm.expectRevert(TravelAgentWallet.NotOwner.selector);
        wallet.setCreditModule(other);

        vm.stopPrank();
    }

    function test_SetAgent_UpdatesAgent() public {
        vm.prank(owner);
        wallet.setAgent(other);
        assertEq(wallet.agent(), other);
    }

    /* ------------------------------------------------------------------ */
    /* executeTravelPayment - direct payment (tokenIn == tokenOut)         */
    /* ------------------------------------------------------------------ */

    function test_ExecuteTravelPayment_DirectPayment() public {
        uint256 amount = ONE * 50;
        _fundWallet(usdm, amount);

        vm.expectEmit(true, true, true, true);
        emit TravelAgentWallet.TravelPaymentExecuted(
            address(usdm), address(usdm), amount, amount, recipient, "Lagos market stall - June stock"
        );

        vm.prank(agent);
        wallet.executeTravelPayment(
            address(usdm), address(usdm), amount, amount, address(0), "", recipient, "Lagos market stall - June stock"
        );

        assertEq(usdm.balanceOf(recipient), amount);
    }

    function test_ExecuteTravelPayment_RevertsForNonAgent() public {
        uint256 amount = ONE * 50;
        _fundWallet(usdm, amount);

        vm.prank(other);
        vm.expectRevert(TravelAgentWallet.NotAgent.selector);
        wallet.executeTravelPayment(
            address(usdm), address(usdm), amount, amount, address(0), "", recipient, "memo"
        );
    }

    /* ------------------------------------------------------------------ */
    /* executeTravelPayment - daily limit                                   */
    /* ------------------------------------------------------------------ */

    function test_ExecuteTravelPayment_DailyLimitEnforcedAndResets() public {
        uint256 limit = ONE * 100;
        _fundWallet(usdm, ONE * 1000);

        vm.prank(owner);
        wallet.setDailyLimit(address(usdm), limit);

        vm.prank(agent);
        wallet.executeTravelPayment(
            address(usdm), address(usdm), limit, limit, address(0), "", recipient, "first payment"
        );

        vm.prank(agent);
        vm.expectRevert(TravelAgentWallet.DailyLimitExceeded.selector);
        wallet.executeTravelPayment(
            address(usdm), address(usdm), 1, 1, address(0), "", recipient, "over limit"
        );

        vm.warp(block.timestamp + DAY);

        vm.prank(agent);
        wallet.executeTravelPayment(
            address(usdm), address(usdm), limit, limit, address(0), "", recipient, "next day payment"
        );
    }

    /* ------------------------------------------------------------------ */
    /* executeTravelPayment - swap and pay                                  */
    /* ------------------------------------------------------------------ */

    function test_ExecuteTravelPayment_SwapsAndPaysThroughAllowlistedRouter() public {
        uint256 amountIn = ONE * 100;
        uint256 rateNumerator = 130;
        uint256 rateDenominator = 1;
        uint256 expectedOut = (amountIn * rateNumerator) / rateDenominator;

        _fundWallet(usdm, amountIn);
        kesm.mint(address(router), expectedOut);

        vm.prank(owner);
        wallet.setRouterAllowed(address(router), true);

        bytes memory swapData = abi.encodeCall(
            MockRouter.swap, (address(usdm), address(kesm), amountIn, rateNumerator, rateDenominator)
        );

        vm.expectEmit(true, true, true, true);
        emit TravelAgentWallet.TravelPaymentExecuted(
            address(usdm), address(kesm), amountIn, expectedOut, recipient, "Nairobi taxi fare"
        );

        vm.prank(agent);
        wallet.executeTravelPayment(
            address(usdm), address(kesm), amountIn, expectedOut, address(router), swapData, recipient, "Nairobi taxi fare"
        );

        assertEq(kesm.balanceOf(recipient), expectedOut);
        assertEq(usdm.allowance(address(wallet), address(router)), 0);
    }

    function test_ExecuteTravelPayment_RevertsWhenRouterNotAllowlisted() public {
        uint256 amountIn = ONE * 100;
        _fundWallet(usdm, amountIn);

        bytes memory swapData = abi.encodeCall(MockRouter.swap, (address(usdm), address(kesm), amountIn, 130, 1));

        vm.prank(agent);
        vm.expectRevert(TravelAgentWallet.RouterNotAllowed.selector);
        wallet.executeTravelPayment(
            address(usdm), address(kesm), amountIn, 0, address(router), swapData, recipient, "memo"
        );
    }

    function test_ExecuteTravelPayment_RevertsOnSlippage() public {
        uint256 amountIn = ONE * 100;
        uint256 rateNumerator = 130;
        uint256 rateDenominator = 1;
        uint256 actualOut = (amountIn * rateNumerator) / rateDenominator;

        _fundWallet(usdm, amountIn);
        kesm.mint(address(router), actualOut);

        vm.prank(owner);
        wallet.setRouterAllowed(address(router), true);

        bytes memory swapData = abi.encodeCall(
            MockRouter.swap, (address(usdm), address(kesm), amountIn, rateNumerator, rateDenominator)
        );

        vm.prank(agent);
        vm.expectRevert(TravelAgentWallet.SlippageExceeded.selector);
        wallet.executeTravelPayment(
            address(usdm), address(kesm), amountIn, actualOut + 1, address(router), swapData, recipient, "memo"
        );
    }

    /* ------------------------------------------------------------------ */
    /* executeTravelPayment - credit module hook                           */
    /* ------------------------------------------------------------------ */

    function test_ExecuteTravelPayment_RevertsWithInsufficientBalanceWhenNoCreditModule() public {
        uint256 amount = ONE * 10;

        vm.prank(agent);
        vm.expectRevert(TravelAgentWallet.InsufficientBalance.selector);
        wallet.executeTravelPayment(
            address(usdm), address(usdm), amount, amount, address(0), "", recipient, "memo"
        );
    }

    function test_ExecuteTravelPayment_CreditModuleGrantsAdvance() public {
        MockCreditModule creditModule = new MockCreditModule(true);
        uint256 shortfall = ONE * 10;
        usdm.mint(address(creditModule), shortfall);

        vm.prank(owner);
        wallet.setCreditModule(address(creditModule));

        vm.expectEmit(true, false, false, true);
        emit TravelAgentWallet.AdvanceRequested(address(usdm), shortfall, true);

        vm.prank(agent);
        wallet.executeTravelPayment(
            address(usdm), address(usdm), shortfall, shortfall, address(0), "", recipient, "covered by advance"
        );

        assertEq(usdm.balanceOf(recipient), shortfall);
    }

    function test_ExecuteTravelPayment_RevertsWithAdvanceDeniedWhenModuleRefuses() public {
        MockCreditModule creditModule = new MockCreditModule(false);

        vm.prank(owner);
        wallet.setCreditModule(address(creditModule));

        uint256 amount = ONE * 10;
        vm.prank(agent);
        vm.expectRevert(TravelAgentWallet.AdvanceDenied.selector);
        wallet.executeTravelPayment(
            address(usdm), address(usdm), amount, amount, address(0), "", recipient, "memo"
        );
    }

    /* ------------------------------------------------------------------ */
    /* UUPS upgradeability                                                  */
    /* ------------------------------------------------------------------ */

    function test_Upgrade_OwnerCanUpgradeAndStateIsPreserved() public {
        uint256 amount = ONE * 50;
        _fundWallet(usdm, amount);

        TravelAgentWalletV2Mock newImplementation = new TravelAgentWalletV2Mock();

        vm.prank(owner);
        wallet.upgradeToAndCall(address(newImplementation), "");

        // Storage (owner, agent, balances) is preserved across the upgrade.
        assertEq(wallet.owner(), owner);
        assertEq(wallet.agent(), agent);
        assertEq(usdm.balanceOf(address(wallet)), amount);

        // New logic is live.
        assertEq(TravelAgentWalletV2Mock(address(wallet)).version(), "v2");
    }

    function test_Upgrade_RevertsForNonOwner() public {
        TravelAgentWalletV2Mock newImplementation = new TravelAgentWalletV2Mock();

        vm.prank(other);
        vm.expectRevert(TravelAgentWallet.NotOwner.selector);
        wallet.upgradeToAndCall(address(newImplementation), "");
    }
}

/// @dev Minimal V2 stand-in used only to prove the proxy can be upgraded by the owner
/// and that existing storage survives the swap.
contract TravelAgentWalletV2Mock is TravelAgentWallet {
    function version() external pure returns (string memory) {
        return "v2";
    }
}
