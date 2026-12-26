// SPDX-License-Identifier: GPL-3.0
/*
    Copyright 2021 0KIMS association.

    This file is generated with [snarkJS](https://github.com/iden3/snarkjs).

    snarkJS is a free software: you can redistribute it and/or modify it
    under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    snarkJS is distributed in the hope that it will be useful, but WITHOUT
    ANY WARRANTY; without even the implied warranty of MERCHANTABILITY
    or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public
    License for more details.

    You should have received a copy of the GNU General Public License
    along with snarkJS. If not, see <https://www.gnu.org/licenses/>.
*/

pragma solidity >=0.7.0 <0.9.0;

/// ─────────────────────────────────────────────────────────────────────────────
/// RENAMED BY HAND, AND THE RENAME IS THE ONLY EDIT TO THE GENERATED CODE.
///
/// snarkjs names every verifier it exports `Groth16Verifier`, and
/// contracts/Verifier.sol already holds that name. This one is
/// `BallotProofVerifier`. Regenerating the file brings the generated name back
/// and takes this comment away: rename it again, put the comment back, and
/// change nothing in the code below. Step 4d of circuits/COMPILE.md says so
/// beside the command.
///
/// WHAT A PROOF ACCEPTED HERE SAYS. That whoever made it knows the secret
/// behind this session label, that the seal hides a leaf made from the same
/// secret, and that the proof was made for this ballot. It says nothing about
/// who that person is, whether they were leaned on, or whether the ballot will
/// be counted.
///
/// STATUS: WRITTEN, NOT REVIEWED. The circuit behind this key,
/// circuits/NINBallotProof.circom, has been read by nobody but its author.
///
/// Public signals: four, in the order of build/ballot/NINBallotProof.sym,
/// wires 1 to 4: nullifier, seat_seal, external_nullifier, ballot_hash.
/// src/Poll.sol hands them over in that order.
///
/// ExitProofVerifier.sol takes four signals as well, so the compiler does not
/// tell the two apart. Wired here by mistake, it refuses every ballot. The
/// deployment checklist says which goes where.
///
/// THE CEREMONY BEHIND THIS KEY. Phase 1 is the public Hermez ceremony,
/// powersOfTau28_hez_final_15.ptau, 37,831,832 bytes, blake2b-512
/// 982372c8…2969ae6e. Phase 2, on 26 December 2026, has ONE contributor. For
/// this circuit that means the following: whoever held that contribution could
/// send a ballot under any label that has entered. Good for a test and not for
/// a community. Before the first real participant Phase 2 is run again, open to
/// anyone and with its transcript published, and the verifier deployed is the
/// one from that run.
/// ─────────────────────────────────────────────────────────────────────────────
contract BallotProofVerifier {
    // Scalar field size
    uint256 constant r    = 21888242871839275222246405745257275088548364400416034343698204186575808495617;
    // Base field size
    uint256 constant q   = 21888242871839275222246405745257275088696311157297823662689037894645226208583;

    // Verification Key data
    uint256 constant alphax  = 20491192805390485299153009773594534940189261866228447918068658471970481763042;
    uint256 constant alphay  = 9383485363053290200918347156157836566562967994039712273449902621266178545958;
    uint256 constant betax1  = 4252822878758300859123897981450591353533073413197771768651442665752259397132;
    uint256 constant betax2  = 6375614351688725206403948262868962793625744043794305715222011528459656738731;
    uint256 constant betay1  = 21847035105528745403288232691147584728191162732299865338377159692350059136679;
    uint256 constant betay2  = 10505242626370262277552901082094356697409835680220590971873171140371331206856;
    uint256 constant gammax1 = 11559732032986387107991004021392285783925812861821192530917403151452391805634;
    uint256 constant gammax2 = 10857046999023057135944570762232829481370756359578518086990519993285655852781;
    uint256 constant gammay1 = 4082367875863433681332203403145435568316851327593401208105741076214120093531;
    uint256 constant gammay2 = 8495653923123431417604973247489272438418190587263600148770280649306958101930;
    uint256 constant deltax1 = 5127001717129091741735494144839893303963252698966200956734989527539913255;
    uint256 constant deltax2 = 1087729886779901137698172537848689589673100842506821091972789647028980627558;
    uint256 constant deltay1 = 846950245528441337395201573246819128670206433053646573389555655125017664391;
    uint256 constant deltay2 = 19666946781888806721640916580081429925276910505452643641502262861995244088370;

    
    uint256 constant IC0x = 14742870709804911175709777275968842469820639721365262619029137417874962723028;
    uint256 constant IC0y = 16924975838514735282196725619389657904040995713063488642764150458755372445598;
    
    uint256 constant IC1x = 18336159361768998601025883582954104076268260549283533034521830947820937592226;
    uint256 constant IC1y = 2527197473608655622294103894564365825373036019369284011057471852305478426903;
    
    uint256 constant IC2x = 8488527176186402700949981587336005478434064085445879170160693859976582500561;
    uint256 constant IC2y = 21869838026261515770655716297071213707876965844428695963296251576914600607880;
    
    uint256 constant IC3x = 1147015481011736294733297657072749299392648489921514808478748505333677787408;
    uint256 constant IC3y = 12917166794573429238486165548254404036543512334374525938849367217201586057793;
    
    uint256 constant IC4x = 14376398257883750997485562129993254308515799600548816965881336565913799781034;
    uint256 constant IC4y = 12937911744212973821604171264502309998527372708794746772112745063983124652532;
    
 
    // Memory data
    uint16 constant pVk = 0;
    uint16 constant pPairing = 128;

    uint16 constant pLastMem = 896;

    function verifyProof(uint[2] calldata _pA, uint[2][2] calldata _pB, uint[2] calldata _pC, uint[4] calldata _pubSignals) public view returns (bool) {
        assembly {
            function checkField(v) {
                if iszero(lt(v, r)) {
                    mstore(0, 0)
                    return(0, 0x20)
                }
            }
            
            // G1 function to multiply a G1 value(x,y) to value in an address
            function g1_mulAccC(pR, x, y, s) {
                let success
                let mIn := mload(0x40)
                mstore(mIn, x)
                mstore(add(mIn, 32), y)
                mstore(add(mIn, 64), s)

                success := staticcall(sub(gas(), 2000), 7, mIn, 96, mIn, 64)

                if iszero(success) {
                    mstore(0, 0)
                    return(0, 0x20)
                }

                mstore(add(mIn, 64), mload(pR))
                mstore(add(mIn, 96), mload(add(pR, 32)))

                success := staticcall(sub(gas(), 2000), 6, mIn, 128, pR, 64)

                if iszero(success) {
                    mstore(0, 0)
                    return(0, 0x20)
                }
            }

            function checkPairing(pA, pB, pC, pubSignals, pMem) -> isOk {
                let _pPairing := add(pMem, pPairing)
                let _pVk := add(pMem, pVk)

                mstore(_pVk, IC0x)
                mstore(add(_pVk, 32), IC0y)

                // Compute the linear combination vk_x
                
                g1_mulAccC(_pVk, IC1x, IC1y, calldataload(add(pubSignals, 0)))
                
                g1_mulAccC(_pVk, IC2x, IC2y, calldataload(add(pubSignals, 32)))
                
                g1_mulAccC(_pVk, IC3x, IC3y, calldataload(add(pubSignals, 64)))
                
                g1_mulAccC(_pVk, IC4x, IC4y, calldataload(add(pubSignals, 96)))
                

                // -A
                mstore(_pPairing, calldataload(pA))
                mstore(add(_pPairing, 32), mod(sub(q, calldataload(add(pA, 32))), q))

                // B
                mstore(add(_pPairing, 64), calldataload(pB))
                mstore(add(_pPairing, 96), calldataload(add(pB, 32)))
                mstore(add(_pPairing, 128), calldataload(add(pB, 64)))
                mstore(add(_pPairing, 160), calldataload(add(pB, 96)))

                // alpha1
                mstore(add(_pPairing, 192), alphax)
                mstore(add(_pPairing, 224), alphay)

                // beta2
                mstore(add(_pPairing, 256), betax1)
                mstore(add(_pPairing, 288), betax2)
                mstore(add(_pPairing, 320), betay1)
                mstore(add(_pPairing, 352), betay2)

                // vk_x
                mstore(add(_pPairing, 384), mload(add(pMem, pVk)))
                mstore(add(_pPairing, 416), mload(add(pMem, add(pVk, 32))))


                // gamma2
                mstore(add(_pPairing, 448), gammax1)
                mstore(add(_pPairing, 480), gammax2)
                mstore(add(_pPairing, 512), gammay1)
                mstore(add(_pPairing, 544), gammay2)

                // C
                mstore(add(_pPairing, 576), calldataload(pC))
                mstore(add(_pPairing, 608), calldataload(add(pC, 32)))

                // delta2
                mstore(add(_pPairing, 640), deltax1)
                mstore(add(_pPairing, 672), deltax2)
                mstore(add(_pPairing, 704), deltay1)
                mstore(add(_pPairing, 736), deltay2)


                let success := staticcall(sub(gas(), 2000), 8, _pPairing, 768, _pPairing, 0x20)

                isOk := and(success, mload(_pPairing))
            }

            let pMem := mload(0x40)
            mstore(0x40, add(pMem, pLastMem))

            // Validate that all evaluations ∈ F
            
            checkField(calldataload(add(_pubSignals, 0)))
            
            checkField(calldataload(add(_pubSignals, 32)))
            
            checkField(calldataload(add(_pubSignals, 64)))
            
            checkField(calldataload(add(_pubSignals, 96)))
            

            // Validate all evaluations
            let isValid := checkPairing(_pA, _pB, _pC, _pubSignals, pMem)

            mstore(0, isValid)
             return(0, 0x20)
         }
     }
 }
