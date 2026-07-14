// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

contract DataOracle {
    using ECDSA for bytes32;

    struct Report {
        uint256 value;
        uint256 timestamp;
    }

    address[] public reporters;
    mapping(address => bool) public isReporter;
    uint256 public minReportersRequired;
    uint256 public maxStalenessPeriod;

    bytes32 public constant DATA_TYPE = keccak256("DataOracleReport(uint256 value,uint256 timestamp)");

    Report public latestReport;

    event ReportUpdated(uint256 newValue, uint256 timestamp);

    constructor(address[] memory _reporters, uint256 _minReportersRequired, uint256 _maxStaleness) {
        require(_reporters.length >= _minReportersRequired, "Insufficient reporters list");
        
        for(uint256 i = 0; i < _reporters.length; i++) {
            address reporter = _reporters[i];
            require(reporter != address(0), "Invalid reporter address");
            require(!isReporter[reporter], "Reporter duplicate");
            isReporter[reporter] = true;
        }
        reporters = _reporters;
        minReportersRequired = _minReportersRequired;
        maxStalenessPeriod = _maxStaleness;
    }

    function updateFeed(
        uint256 _value,
        uint256 _timestamp,
        bytes[] calldata _signatures
    ) external {
        require(_timestamp <= block.timestamp, "Future timestamp provided");
        require(_timestamp > latestReport.timestamp, "Stale or older report");
        require(_signatures.length >= minReportersRequired, "Insufficient signatures");

        bytes32 messageHash = keccak256(abi.encodePacked(DATA_TYPE, _value, _timestamp));
        bytes32 ethSignedMessageHash = MessageHashUtils.toEthSignedMessageHash(messageHash);

        address lastSigner = address(0);
        uint256 validSignatures = 0;

        for (uint256 i = 0; i < _signatures.length; i++) {
            address signer = ethSignedMessageHash.recover(_signatures[i]);
            
            require(signer > lastSigner, "Signatures not sorted to prevent duplication");
            lastSigner = signer;

            if (isReporter[signer]) {
                validSignatures++;
            }
        }

        require(validSignatures >= minReportersRequired, "Insufficient verified signatures");

        latestReport = Report({
            value: _value,
            timestamp: _timestamp
        });

        emit ReportUpdated(_value, _timestamp);
    }

    function getValidatedData() external view returns (uint256) {
        require(latestReport.timestamp != 0, "No data reported yet");
        require(block.timestamp - latestReport.timestamp <= maxStalenessPeriod, "Oracle data feed is stale");
        return latestReport.value;
    }
}
