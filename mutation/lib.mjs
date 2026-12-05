/**
  @file mutation/lib.mjs
  @brief Pure helpers for the mutation runner
  @details No filesystem or process access lives here, so the behaviour below
    can be unit tested without a SAS server.  See mutation/README.md for what a
    mutation is and how the outcomes are interpreted.

**/

/**
  @brief Applies one reviewed mutation to a source file
  @details The pattern must match exactly once.  A pattern that matches nothing
    means the macro has changed and the mutation is stale; a pattern that
    matches more than once would change sites the reviewer did not look at.
    Both are errors rather than a silent no-op or a wider blast radius.

  @param {string} source the unmutated file contents
  @param {object} mutation a definition with `id`, `find` and `replace`
  @return {string} the mutated file contents

**/
export function applyMutation(source, mutation) {
  const { id, find, replace } = mutation

  if (typeof find !== 'string' || find.length === 0) {
    throw new Error(`mutation ${id}: find must be a non-empty string`)
  }
  if (typeof replace !== 'string') {
    throw new Error(`mutation ${id}: replace must be a string`)
  }
  if (find === replace) {
    throw new Error(`mutation ${id}: find and replace are identical`)
  }

  const matches = source.split(find).length - 1

  if (matches === 0) {
    throw new Error(
      `mutation ${id}: pattern not found - the macro changed, so re-review the mutation`
    )
  }
  if (matches > 1) {
    throw new Error(
      `mutation ${id}: pattern matches ${matches} times - narrow it with more surrounding context so exactly one site changes`
    )
  }

  return source.split(find).join(replace)
}

/**
  @brief Turns the point where a run stopped into an outcome

  @details A mutation that will not compile, or that does not appear in the
    compiled output, tells us nothing about the tests, so it is invalid rather
    than killed.  A failure to deploy or to obtain a result is an infrastructure
    error, which is not evidence of a good or bad test either.

  @param {string} stage one of build, verify, deploy, execute, test
  @param {boolean} [testPassed] required when stage is test
  @return {string} killed, survived, invalid or error

**/
export function classify(stage, testPassed) {
  switch (stage) {
    case 'build':
    case 'verify':
      return 'invalid'
    case 'deploy':
    case 'execute':
      return 'error'
    case 'test':
      if (typeof testPassed !== 'boolean') {
        throw new Error('classify: testPassed is required for a test result')
      }
      return testPassed ? 'survived' : 'killed'
    default:
      throw new Error(`classify: unknown stage ${stage}`)
  }
}

/**
  @brief Reads the pass/fail state out of a testResults.json report

  @details The summary counters in the report are not reliable for this: a test
    whose assertions ran and failed can still be counted under
    `failed_to_complete`, with `completed_with_failures` left at zero.  The
    per-assertion rows under `sasjs_test_meta` say what actually happened, so
    those are what the runner reads.  A test with no rows at all (for example an
    undeployed service) produced no result, which is not a pass and not a kill.

  @param {object} report parsed testResults.json
  @return {object} {tests, completed, passed, failed}

**/
export function readTestOutcome(report) {
  const rowsOf = (test) => (Array.isArray(test.result) ? test.result : null)
  const verdict = (row) =>
    String(row.TEST_RESULT ?? row.result ?? '').toUpperCase()

  let tests = 0
  let completed = 0
  let failedRows = 0
  let passedRows = 0

  for (const target of report.sasjs_test_meta ?? []) {
    for (const test of target.results ?? []) {
      tests++
      const rows = rowsOf(test)
      if (rows) {
        completed++
        for (const row of rows) {
          if (verdict(row) === 'FAIL') failedRows++
          if (verdict(row) === 'PASS') passedRows++
        }
      } else if (verdict(test) === 'FAIL') {
        completed++
        failedRows++
      }
    }
  }

  return {
    tests,
    completed: completed > 0,
    passed: completed > 0 && failedRows === 0 && passedRows > 0,
    failed: completed > 0 && failedRows > 0
  }
}

/**
  @brief Compares each outcome with the expectation recorded in the definition
  @details A survivor is only a finding when the reviewer expected the test to
    catch the change.  Equivalent mutants are recorded as `expected: survived`
    with a note explaining why the change cannot alter behaviour.

  @param {Array<object>} results entries with `id`, `expected` and `outcome`
  @return {object} counts plus the ids that did not match the expectation

**/
export function summarise(results) {
  const counts = { killed: 0, survived: 0, invalid: 0, error: 0 }
  const unexpected = []

  for (const entry of results) {
    counts[entry.outcome] = (counts[entry.outcome] ?? 0) + 1
    if (entry.outcome !== entry.expected) unexpected.push(entry.id)
  }

  return { counts, unexpected }
}
