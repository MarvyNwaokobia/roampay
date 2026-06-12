// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {ICreditModule} from "./interfaces/ICreditModule.sol";

/// @title TravelAgentWallet
/// @notice A non-custodial-per-user smart wallet that an ERC-8004-registered AI agent
///         operates on behalf of its owner. The owner deposits stablecoins and grants the
///         agent a capped daily allowance. The agent can then autonomously convert between
///         Mento local-currency stablecoins (via an allowlisted router) and pay a recipient
///         in one transaction -- e.g. "I'm in Lagos, pay this 5,000 NGNm invoice from my
///         KESm balance."
/// @dev Deployed behind a UUPS proxy so the wallet's address -- and any ERC-8004 identity or
///      reputation tied to it -- stays stable across logic upgrades.
contract TravelAgentWallet is Initializable, UUPSUpgradeable {
    using SafeERC20 for IERC20;

    address public owner;
    address public agent;

    /// @notice Future-vision hook: a reputation-backed liquidity module (see ICreditModule).
    ///         address(0) == disabled. When set, balance shortfalls during
    ///         executeTravelPayment are routed here instead of reverting.
    address public creditModule;

    /// @notice Routers (e.g. Mento V3 Router) the owner has approved the agent to swap through.
    mapping(address => bool) public allowedRouters;

    /// @notice Per-token daily spend cap for the agent. 0 == unlimited.
    mapping(address => uint256) public dailyLimit;
    mapping(address => uint256) public spentToday;
    mapping(address => uint256) public lastSpendDay;

    event Deposited(address indexed from, address indexed token, uint256 amount);
    event Withdrawn(address indexed token, uint256 amount, address indexed to);
    event AgentUpdated(address indexed newAgent);
    event RouterAllowed(address indexed router, bool allowed);
    event DailyLimitSet(address indexed token, uint256 limit);
    event CreditModuleSet(address indexed module);
    event AdvanceRequested(address indexed token, uint256 amount, bool granted);
    event TravelPaymentExecuted(
        address indexed tokenIn,
        address indexed tokenOut,
        uint256 amountIn,
        uint256 amountOut,
        address indexed recipient,
        string memo
    );

    error NotOwner();
    error NotAgent();
    error RouterNotAllowed();
    error DailyLimitExceeded();
    error InsufficientBalance();
    error AdvanceDenied();
    error SlippageExceeded();
    error SwapFailed();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlyAgent() {
        if (msg.sender != agent) revert NotAgent();
        _;
    }

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address _owner, address _agent) external initializer {
        owner = _owner;
        agent = _agent;
    }

    /// @dev UUPS upgrade authorization. Only the owner may upgrade the implementation.
    function _authorizeUpgrade(address) internal view override onlyOwner {}

    /// @notice Deposit `amount` of `token` into the wallet. Caller must have approved this contract.
    function deposit(address token, uint256 amount) external {
        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);
        emit Deposited(msg.sender, token, amount);
    }

    /// @notice Withdraw `amount` of `token` to `to`. Owner only.
    function withdraw(address token, uint256 amount, address to) external onlyOwner {
        IERC20(token).safeTransfer(to, amount);
        emit Withdrawn(token, amount, to);
    }

    /// @notice Replace the agent's operating key. Owner only.
    function setAgent(address _agent) external onlyOwner {
        agent = _agent;
        emit AgentUpdated(_agent);
    }

    /// @notice Allow or revoke a swap router the agent may route through. Owner only.
    function setRouterAllowed(address router, bool allowed) external onlyOwner {
        allowedRouters[router] = allowed;
        emit RouterAllowed(router, allowed);
    }

    /// @notice Set the agent's daily spend cap for `token`. 0 == unlimited. Owner only.
    function setDailyLimit(address token, uint256 limit) external onlyOwner {
        dailyLimit[token] = limit;
        emit DailyLimitSet(token, limit);
    }

    /// @notice Point the wallet at a future credit module (see ICreditModule). Owner only.
    function setCreditModule(address module) external onlyOwner {
        creditModule = module;
        emit CreditModuleSet(module);
    }

    /// @notice Agent-executed travel payment.
    /// @dev If `tokenIn == tokenOut`, this is a direct payment (no swap). Otherwise `router`
    ///      must be allowlisted and `swapData` is forwarded as-is (router pulls `amountIn`
    ///      of `tokenIn` via the allowance this contract grants it).
    /// @param tokenIn Token the agent is spending from the wallet's balance.
    /// @param tokenOut Token the recipient is paid in.
    /// @param amountIn Amount of `tokenIn` to spend (counted against the daily limit).
    /// @param minAmountOut Minimum acceptable `tokenOut` received from the swap.
    /// @param router Allowlisted router to call for the swap (ignored if tokenIn == tokenOut).
    /// @param swapData Pre-encoded call data for `router` (e.g. Mento V3 Router swap call).
    /// @param recipient Address to receive `tokenOut`.
    /// @param memo Free-form note (e.g. "Lagos market stall - June stock").
    function executeTravelPayment(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 minAmountOut,
        address router,
        bytes calldata swapData,
        address recipient,
        string calldata memo
    ) external onlyAgent returns (uint256 amountOut) {
        _checkAndUpdateDailyLimit(tokenIn, amountIn);
        _ensureBalance(tokenIn, amountIn);

        if (tokenIn == tokenOut) {
            amountOut = amountIn;
        } else {
            if (!allowedRouters[router]) revert RouterNotAllowed();

            IERC20(tokenIn).forceApprove(router, amountIn);
            uint256 outBalanceBefore = IERC20(tokenOut).balanceOf(address(this));

            (bool success, ) = router.call(swapData);
            if (!success) revert SwapFailed();

            amountOut = IERC20(tokenOut).balanceOf(address(this)) - outBalanceBefore;
            if (amountOut < minAmountOut) revert SlippageExceeded();

            // Clear any leftover allowance so unused approvals don't linger.
            IERC20(tokenIn).forceApprove(router, 0);
        }

        IERC20(tokenOut).safeTransfer(recipient, amountOut);
        emit TravelPaymentExecuted(tokenIn, tokenOut, amountIn, amountOut, recipient, memo);
    }

    /// @dev Resets the daily counter on a new day, then checks `amount` against the cap.
    function _checkAndUpdateDailyLimit(address token, uint256 amount) internal {
        uint256 today = block.timestamp / 1 days;
        if (lastSpendDay[token] != today) {
            lastSpendDay[token] = today;
            spentToday[token] = 0;
        }

        uint256 limit = dailyLimit[token];
        if (limit > 0) {
            uint256 newSpent = spentToday[token] + amount;
            if (newSpent > limit) revert DailyLimitExceeded();
            spentToday[token] = newSpent;
        } else {
            spentToday[token] += amount;
        }
    }

    /// @dev Ensures the wallet holds at least `amount` of `token`, requesting an advance
    ///      from `creditModule` (if set) to cover any shortfall.
    function _ensureBalance(address token, uint256 amount) internal {
        uint256 balance = IERC20(token).balanceOf(address(this));
        if (balance >= amount) return;

        if (creditModule == address(0)) revert InsufficientBalance();

        uint256 shortfall = amount - balance;
        bool granted = ICreditModule(creditModule).requestAdvance(owner, token, shortfall);
        emit AdvanceRequested(token, shortfall, granted);
        if (!granted) revert AdvanceDenied();

        if (IERC20(token).balanceOf(address(this)) < amount) revert InsufficientBalance();
    }
}
