const assert = require('node:assert/strict');
const { EVM, EVMError, version } = require('..');

assert.match(version(), /zig-evm/);
const evm = new EVM();
const expected = Buffer.alloc(32);
expected[31] = 7;
let result;
try {
  evm.setGasLimit(100000);
  const failure = evm.execute('03'); // SUB with an empty stack
  assert.equal(failure.success, false);
  assert.equal(failure.errorCode, EVMError.STACK_UNDERFLOW);
  assert.deepEqual(failure.returnData, Buffer.alloc(0));

  evm.reset();
  evm.setGasLimit(100000n);
  // PUSH1 3, PUSH1 10, SUB, PUSH1 0, MSTORE, PUSH1 32, PUSH1 0, RETURN
  result = evm.execute(Buffer.from('6003600a0360005260206000f3', 'hex'));
  assert.equal(result.success, true);
  assert.equal(result.errorCode, EVMError.OK);
  assert.equal(result.reverted, false);
  assert.equal(result.gasUsed + result.gasRemaining, 100000n);
  assert.equal(result.gasUsed, evm.gasUsed);
  assert.equal(result.gasRemaining, evm.gasRemaining);
  assert.deepEqual(evm.getReturnData(), expected);
} finally {
  evm.destroy();
}
assert.deepEqual(result.returnData, expected);
