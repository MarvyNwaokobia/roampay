// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Hook for a future reputation-backed liquidity module.
/// @dev Not implemented in this hackathon submission. TravelAgentWallet calls
///      into this interface only when a balance shortfall occurs and a module
///      has been set by the owner. With no module set, shortfalls simply revert.
///      This is the integration point for the "agent-to-agent micro-credit"
///      feature described in the project roadmap: an agent with a strong
///      onchain reputation (ERC-8004 Reputation Registry) could be fronted
///      a short-term advance by other agents/pools, repaid automatically
///      once the user's funds settle.
interface ICreditModule {
    /// @notice Requests an advance of `amount` of `token` on behalf of `user`.
    /// @return granted True if the module funded the wallet with `amount` of `token`.
    function requestAdvance(address user, address token, uint256 amount) external returns (bool granted);

    /// @notice Notifies the module that `user` repaid `amount` of `token`.
    function notifyRepayment(address user, address token, uint256 amount) external;
}
