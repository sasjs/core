import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import test from 'node:test'
import { fileURLToPath } from 'node:url'

import {
  applyMutation,
  classify,
  countOccurrences,
  mutationReachedBuild,
  readTestOutcome,
  summarise,
  testNameFromProgram,
  testsContaining
} from './lib.mjs'

const HERE = dirname(fileURLToPath(import.meta.url))

const mutation = (overrides = {}) => ({
  id: 'test-mutation',
  find: 'alpha',
  replace: 'beta',
  ...overrides
})

test('applies a change that matches exactly once', () => {
  assert.equal(applyMutation('one alpha two', mutation()), 'one beta two')
})

test('refuses a change that matches nothing', () => {
  assert.throws(() => applyMutation('one two', mutation()), /pattern not found/)
})

test('refuses a change that matches more than once', () => {
  assert.throws(() => applyMutation('alpha alpha', mutation()), /matches 2 times/)
})

test('refuses an empty pattern', () => {
  assert.throws(() => applyMutation('alpha', mutation({ find: '' })), /non-empty/)
})

test('refuses a no-op change', () => {
  assert.throws(
    () => applyMutation('alpha', mutation({ replace: 'alpha' })),
    /identical/
  )
})

test('counts occurrences of a literal', () => {
  assert.equal(countOccurrences('a b a b a', 'a'), 3)
  assert.equal(countOccurrences('a b a b a', 'c'), 0)
  assert.equal(countOccurrences('a b a b a', ''), 0)
})

test('derives the test name from a compiled program name', () => {
  assert.equal(testNameFromProgram('mf_getvarlist.test.sas'), 'mf_getvarlist')
  assert.equal(testNameFromProgram('mf_getvarlist.test.2.sas'), 'mf_getvarlist')
  assert.equal(testNameFromProgram('mp_jsonout.test.nofix.sas'), 'mp_jsonout')
})

test('ignores programs that are not tests', () => {
  assert.equal(testNameFromProgram('mf_getvarlist.sas'), null)
  assert.equal(testNameFromProgram('testinit.sas'), null)
  assert.equal(testNameFromProgram('notes.txt'), null)
})

test('selects every test whose compiled program contains the text', () => {
  const programs = [
    { name: 'mf_getvarlist', content: 'alpha' },
    { name: 'mp_derivedvars', content: 'alpha' },
    { name: 'mp_jsonout', content: 'gamma' }
  ]
  assert.deepEqual(testsContaining(programs, 'alpha'), [
    'mf_getvarlist',
    'mp_derivedvars'
  ])
})

test('a test with variants is named once per program but deduplicated', () => {
  const programs = [
    { name: 'mf_getvarlist', content: 'alpha' },
    { name: 'mf_getvarlist', content: 'alpha' }
  ]
  assert.deepEqual(testsContaining(programs, 'alpha'), ['mf_getvarlist'])
})

test('no text matches nothing', () => {
  assert.deepEqual(testsContaining([{ name: 'x', content: 'alpha' }], ''), [])
  assert.deepEqual(testsContaining([{ name: 'x', content: 'alpha' }], 'beta'), [])
})

const substitution = { id: 's', find: 'alpha', replace: 'beta' }
const insertion = { id: 'i', find: 'alpha', replace: 'alpha more' }

test('accepts a build where the change replaced exactly one occurrence', () => {
  assert.equal(
    mutationReachedBuild({ find: 1, replace: 0 }, { find: 0, replace: 1 }, substitution),
    true
  )
})

test('accepts a change whose replacement text already existed elsewhere', () => {
  // the replacement appears in a documentation example before the mutation, so
  // the count has to rise by one rather than merely be non-zero
  assert.equal(
    mutationReachedBuild({ find: 1, replace: 2 }, { find: 0, replace: 3 }, substitution),
    true
  )
})

test('accepts an insertion, where the original text survives inside the replacement', () => {
  assert.equal(
    mutationReachedBuild({ find: 1, replace: 0 }, { find: 1, replace: 1 }, insertion),
    true
  )
})

test('rejects a build where the original text is still there', () => {
  assert.equal(
    mutationReachedBuild({ find: 1, replace: 2 }, { find: 1, replace: 2 }, substitution),
    false
  )
})

test('rejects a build where nothing was inserted', () => {
  assert.equal(
    mutationReachedBuild({ find: 1, replace: 0 }, { find: 1, replace: 0 }, insertion),
    false
  )
})

test('rejects a build where the original text was lost without the change', () => {
  assert.equal(
    mutationReachedBuild({ find: 1, replace: 2 }, { find: 0, replace: 2 }, substitution),
    false
  )
})

test('treats a build or verification stop as invalid', () => {
  assert.equal(classify('build'), 'invalid')
  assert.equal(classify('verify'), 'invalid')
})

test('treats a deploy or execute stop as an infrastructure error', () => {
  assert.equal(classify('deploy'), 'error')
  assert.equal(classify('execute'), 'error')
})

const assertion = (verdict, description = 'assertion') => ({
  TEST_RESULT: verdict,
  TEST_DESCRIPTION: description,
  TEST_COMMENTS: ''
})

const reportWith = (...tests) => ({
  sasjs_test_meta: [{ test_target: 'target', results: tests }]
})

const testEntry = (result) => ({ test_loc: 'tests/x.test.sas', result })

test('reads a passing test report', () => {
  const report = reportWith(testEntry([assertion('PASS'), assertion('PASS')]))
  assert.deepEqual(readTestOutcome(report), {
    tests: 1,
    completed: true,
    passed: true,
    failed: false
  })
})

test('reads a failing test report', () => {
  const report = reportWith(testEntry([assertion('PASS'), assertion('FAIL')]))
  assert.deepEqual(readTestOutcome(report), {
    tests: 1,
    completed: true,
    passed: false,
    failed: true
  })
})

test('a failing report is a failure even when the summary calls it incomplete', () => {
  // the CLI can count a test with failed assertions as failed_to_complete, so
  // the per-assertion rows are what decides
  const report = {
    ...reportWith(testEntry([assertion('FAIL')])),
    failed_to_complete: 1,
    completed_with_failures: 0
  }
  const outcome = readTestOutcome(report)
  assert.equal(outcome.completed, true)
  assert.equal(outcome.failed, true)
})

test('a test that produced no result is not a pass', () => {
  const report = reportWith(testEntry('not provided'))
  assert.deepEqual(readTestOutcome(report), {
    tests: 1,
    completed: false,
    passed: false,
    failed: false
  })
})

test('a test with no assertions at all is not a pass', () => {
  const report = reportWith(testEntry([]))
  assert.equal(readTestOutcome(report).passed, false)
})

test('counts outcomes and reports the ones that differ from the expectation', () => {
  const summary = summarise([
    { id: 'a', expected: 'killed', outcome: 'killed' },
    { id: 'b', expected: 'killed', outcome: 'survived' },
    { id: 'c', expected: 'survived', outcome: 'survived' },
    { id: 'd', expected: 'killed', outcome: 'invalid' }
  ])

  assert.deepEqual(summary.counts, { killed: 1, survived: 2, invalid: 1, error: 0 })
  assert.deepEqual(summary.unexpected, ['b', 'd'])
})

test('every reviewed definition matches its macro source exactly once', () => {
  const definitions = JSON.parse(readFileSync(join(HERE, 'mutations.json'), 'utf8'))
  assert.ok(definitions.length > 0)

  for (const entry of definitions) {
    const path = join(HERE, '..', entry.macroPath ?? `base/${entry.macro}.sas`)
    const source = readFileSync(path, 'utf8')
    const matches = source.split(entry.find).length - 1
    assert.equal(matches, 1, `${entry.id} should match its macro exactly once`)
    assert.ok(
      ['killed', 'survived'].includes(entry.expected),
      `${entry.id} needs an expected outcome`
    )
  }
})
