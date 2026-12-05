#!/usr/bin/env node
/**
  @file mutation/run.mjs
  @brief Runs the reviewed mutations against a real SAS environment
  @details For each definition the runner copies the macro folders into a
    temporary project, applies one exact-pattern change, compiles and builds,
    checks that the changed text really reached the compiled output, deploys to
    an isolated app location and runs the named test.  A test that fails means
    the mutation was killed; a test that passes means it survived.

    Nothing is written to the working tree: the source under mutation always
    lives in the temporary copy.  See mutation/README.md for the safety rules
    and for how to read the report.

**/

import { spawnSync } from 'node:child_process'
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  rmSync,
  writeFileSync
} from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, join, resolve } from 'node:path'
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
const REPO = resolve(HERE, '..')

function usage() {
  console.log(`Usage: node mutation/run.mjs [options]

  --target <name>        sasjsconfig target to borrow server settings from
  --definitions <file>   mutation definitions (default mutation/mutations.json)
  --app-loc <path>       isolated app location to deploy to
                         (default <target appLoc>-mutation)
  --cli <file>           path to @sasjs/cli build/index.js (default: the copy in
                         this repo if installed, otherwise npx @sasjs/cli)
  --only <id[,id]>       run a subset of the definitions
  --all-covering         run every test whose compiled program contains the
                         mutation's text, not just the one the definition names
  --report <file>        write the JSON report to a file
  --keep                 keep the temporary project for inspection
  --timeout <seconds>    per command timeout (default 600)

The target must already be authenticated: run
  sasjs auth login -t <name>
from the repository root, or provide SAS_USERNAME and SAS_PASSWORD.`)
}

function parseArgs(argv) {
  const args = { keep: false, timeout: 600 }
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i]
    const next = () => {
      const value = argv[++i]
      if (value === undefined) throw new Error(`${arg} needs a value`)
      return value
    }
    switch (arg) {
      case '--target':
        args.target = next()
        break
      case '--definitions':
        args.definitions = next()
        break
      case '--app-loc':
        args.appLoc = next()
        break
      case '--cli':
        args.cli = next()
        break
      case '--only':
        args.only = next()
          .split(',')
          .map((id) => id.trim())
          .filter(Boolean)
        break
      case '--report':
        args.report = next()
        break
      case '--timeout':
        args.timeout = Number(next())
        break
      case '--keep':
        args.keep = true
        break
      case '--all-covering':
        args.allCovering = true
        break
      case '--help':
      case '-h':
        usage()
        process.exit(0)
        break
      default:
        throw new Error(`unknown argument ${arg}`)
    }
  }
  return args
}

function loadTarget(configPath, name) {
  const config = JSON.parse(readFileSync(configPath, 'utf8'))
  const wanted = name ?? config.defaultTarget ?? 'server'
  const target = (config.targets ?? []).find((entry) => entry.name === wanted)
  if (!target) throw new Error(`target ${wanted} is not in sasjs/sasjsconfig.json`)
  return { config, target, name: wanted }
}

function runSasjs(args, { workDir, env, cli, timeout }) {
  const command = cli
    ? [process.execPath, cli, ...args]
    : ['npx', '--yes', '@sasjs/cli@latest', ...args]

  const result = spawnSync(command[0], command.slice(1), {
    cwd: workDir,
    env,
    encoding: 'utf8',
    timeout
  })

  const output = `${result.stdout ?? ''}${result.stderr ?? ''}`
  return {
    ok: result.status === 0 && !result.error,
    status: result.status,
    output,
    error: result.error
  }
}

function tail(text, lines = 30) {
  return text.trimEnd().split('\n').slice(-lines).join('\n')
}

function failure(step, result) {
  const detail = result.error ? String(result.error.message ?? result.error) : ''
  return `${step} failed (exit ${result.status})${
    detail ? `: ${detail}` : ''
  }\n${tail(result.output)}`
}

function findTestProgram(workDir, testName) {
  const root = join(workDir, 'sasjsbuild', 'tests')
  if (!existsSync(root)) return null
  const prefix = `${testName.toLowerCase()}.test`
  const matches = (name) => {
    const lower = name.toLowerCase()
    return lower.startsWith(prefix) && lower.endsWith('.sas')
  }
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name)
      if (entry.isDirectory()) {
        const found = walk(full)
        if (found) return found
      } else if (matches(entry.name)) {
        return full
      }
    }
    return null
  }
  return walk(root)
}

function loadTestPrograms(workDir) {
  const root = join(workDir, 'sasjsbuild', 'tests')
  if (!existsSync(root)) return []
  const programs = []
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name)
      if (entry.isDirectory()) {
        walk(full)
      } else {
        const name = testNameFromProgram(entry.name)
        if (name) programs.push({ name, path: full, content: readFileSync(full, 'utf8') })
      }
    }
  }
  walk(root)
  return programs
}

function readReport(path) {
  if (!existsSync(path)) return null
  try {
    return JSON.parse(readFileSync(path, 'utf8'))
  } catch {
    return null
  }
}

// A report left behind by an earlier command would otherwise be read as this
// run's result, and a stale failure classifies as a kill - a false negative in
// the one measurement this tool exists to make.  Delete it first, then require
// the run to have written a fresh one.
function runTest(sasjs, { workDir, testName, targetName }) {
  const reportPath = join(workDir, 'sasjsresults', 'testResults.json')
  rmSync(reportPath, { force: true })
  const result = sasjs(['test', testName, '-t', targetName])
  const report = readReport(reportPath)
  return { result, report, outcome: report ? readTestOutcome(report) : null }
}

function prepareProject({ config, target, workDir, appLoc }) {
  // copy the whole working tree apart from build output, so the temp project is
  // exactly what a developer would compile - the test init and term programs,
  // any folder the target names, and the git ignored .env files that hold the
  // sasjs token
  const skip = new Set(['node_modules', '.git', 'sasjsbuild', 'sasjsresults'])
  for (const entry of readdirSync(REPO)) {
    if (skip.has(entry)) continue
    cpSync(join(REPO, entry), join(workDir, entry), { recursive: true })
  }

  const scoped = {
    ...config,
    defaultTarget: target.name,
    targets: [{ ...target, appLoc }]
  }
  mkdirSync(join(workDir, 'sasjs'), { recursive: true })
  writeFileSync(join(workDir, 'sasjs', 'sasjsconfig.json'), JSON.stringify(scoped, null, 2))
}

function main() {
  const args = parseArgs(process.argv.slice(2))
  const configPath = join(REPO, 'sasjs', 'sasjsconfig.json')
  const { config, target, name: targetName } = loadTarget(configPath, args.target)

  const definitions = JSON.parse(
    readFileSync(args.definitions ?? join(HERE, 'mutations.json'), 'utf8')
  )
  const selected = args.only
    ? definitions.filter((entry) => args.only.includes(entry.id))
    : definitions

  if (selected.length === 0) throw new Error('no mutation definitions selected')
  if (args.only) {
    const missing = args.only.filter((id) => !selected.some((entry) => entry.id === id))
    if (missing.length) throw new Error(`unknown mutation id(s): ${missing.join(', ')}`)
  }

  // the runner deploys to a throwaway location: never over the target's own one
  const appLoc = args.appLoc ?? `${target.appLoc}-mutation`
  if (appLoc === target.appLoc) {
    throw new Error(
      `refusing to run: the mutation app location is the target's own (${appLoc})`
    )
  }
  if (!target.serverUrl) {
    throw new Error(`target ${targetName} has no serverUrl`)
  }

  const cli = args.cli ?? (existsSync(join(REPO, 'node_modules', '@sasjs', 'cli'))
    ? join(REPO, 'node_modules', '@sasjs', 'cli', 'build', 'index.js')
    : null)
  const timecap = args.timeout * 1000
  const workDir = mkdtempSync(join(tmpdir(), 'sasjs-core-mutation-'))

  prepareProject({ config, target, workDir, appLoc })

  const env = { ...process.env, macroCorePath: workDir }
  const sasjs = (argv) => runSasjs(argv, { workDir, env, cli, timeout: timecap })

  console.log(`target:      ${targetName} (${target.serverUrl})`)
  console.log(`appLoc:      ${appLoc}`)
  console.log(`project:     ${workDir}`)
  console.log(`definitions: ${selected.length}`)
  if (!cli) console.log('cli:         npx @sasjs/cli@latest')
  console.log('')

  const results = []

  try {
    // a passing baseline first: without it nothing below means anything
    console.log('baseline (unmutated)')
    const build = sasjs(['cb', '-t', targetName])
    if (!build.ok) throw new Error(failure('baseline build', build))
    const deploy = sasjs(['deploy', '-t', targetName])
    if (!deploy.ok) throw new Error(failure('baseline deploy', deploy))

    // the compiled test program is what the server runs, and it inlines the
    // macros the test uses, so its counts say whether the change really reached
    // the code under test.  The whole library pack cannot be used for this: the
    // same text appears in many unrelated macros.
    const baselineCounts = new Map()
    const programPaths = new Map()
    for (const entry of selected) {
      const programPath = findTestProgram(workDir, entry.test)
      if (!programPath) {
        throw new Error(
          `baseline: no compiled program found for test ${entry.test} - the test did not compile`
        )
      }
      const program = readFileSync(programPath, 'utf8')
      programPaths.set(entry.id, programPath)
      const counts = {
        find: countOccurrences(program, entry.find),
        replace: countOccurrences(program, entry.replace)
      }
      if (counts.find === 0) {
        throw new Error(
          `baseline: the compiled program for test ${entry.test} does not contain the text mutation ${entry.id} changes - the test may not inline that macro`
        )
      }
      baselineCounts.set(entry.id, counts)
    }

    // which tests actually execute the macro, read from the compiled programs
    // rather than guessed from imports or names.  The anchor is the macro's own
    // definition, not the text a mutation changes: a line such as dlm=%str( )
    // appears in dozens of unrelated macros, so matching on it would claim
    // coverage that does not exist.
    const programs = loadTestPrograms(workDir)
    const covering = new Map()
    for (const entry of selected) {
      const tests = testsContaining(programs, `%macro ${entry.macro}(`)
      if (!tests.includes(entry.test)) {
        throw new Error(
          `definition ${entry.id} names test ${entry.test}, but that test's compiled program does not contain the definition of ${entry.macro}, so the test does not execute the macro. Tests that do: ${
            tests.join(', ') || 'none'
          }`
        )
      }
      covering.set(entry.id, tests)
      if (tests.length > 1) {
        console.log(`  ${entry.id}: exercised by ${tests.length} tests`)
      }
    }

    const testNames = args.allCovering
      ? [...new Set(selected.flatMap((entry) => covering.get(entry.id)))]
      : [...new Set(selected.map((entry) => entry.test))]
    if (args.allCovering) console.log(`  running ${testNames.length} covering tests`)

    for (const testName of testNames) {
      const { result, outcome } = runTest(sasjs, { workDir, testName, targetName })
      if (!result.ok || !outcome || !outcome.passed) {
        throw new Error(
          `baseline test ${testName} did not pass - fix the test before mutating\n${failure(
            'test',
            result
          )}`
        )
      }
      console.log(`  ${testName}: pass`)
    }
    console.log('')

    for (const entry of selected) {
      const started = Date.now()
      const sourcePath = join(workDir, entry.macroPath ?? `base/${entry.macro}.sas`)
      const pristine = readFileSync(join(REPO, entry.macroPath ?? `base/${entry.macro}.sas`), 'utf8')

      let outcome
      let detail = ''
      let testsRun = 0

      try {
        const mutated = applyMutation(pristine, entry)
        writeFileSync(sourcePath, mutated)

        const build = sasjs(['cb', '-t', targetName])
        if (!build.ok) {
          outcome = classify('build')
          detail = tail(build.output, 8)
        } else {
          // prove the change reached the compiled test program before trusting a
          // result
          const programPath = programPaths.get(entry.id)
          const program = existsSync(programPath) ? readFileSync(programPath, 'utf8') : ''
          const before = baselineCounts.get(entry.id)
          const after = {
            find: countOccurrences(program, entry.find),
            replace: countOccurrences(program, entry.replace)
          }
          if (!mutationReachedBuild(before, after, entry)) {
            outcome = classify('verify')
            detail =
              `the compiled test program does not show the change: find ${before.find}->${after.find}, ` +
              `replace ${before.replace}->${after.replace}`
          } else {
            const deploy = sasjs(['deploy', '-t', targetName])
            if (!deploy.ok) {
              outcome = classify('deploy')
              detail = tail(deploy.output, 8)
            } else {
              const testsToRun = args.allCovering
                ? covering.get(entry.id)
                : [entry.test]
              let ran = 0
              let firstFailure = null

              for (const testName of testsToRun) {
                const { result, report, outcome: testOutcome } = runTest(sasjs, {
                  workDir,
                  testName,
                  targetName
                })
                ran++

                if (!testOutcome || !testOutcome.completed) {
                  outcome = classify('execute')
                  detail = `${testName} produced no result\n${tail(result.output, 6)}`
                  break
                }
                if (testOutcome.passed && !result.ok) {
                  // a non-zero exit with a clean report means the two disagree,
                  // so the run is not evidence that the test passed
                  outcome = classify('execute')
                  detail = `the CLI exited ${result.status} for ${testName} but the report shows no failed assertion`
                  break
                }
                if (testOutcome.failed) {
                  firstFailure = { testName, report }
                  break
                }
              }

              if (!outcome) {
                outcome = classify('test', firstFailure === null)
                if (firstFailure) {
                  detail = `${firstFailure.testName}: ${failedAssertions(firstFailure.report)}`
                }
              }
              testsRun = ran
            }
          }
        }
      } catch (err) {
        outcome = 'invalid'
        detail = err.message
      } finally {
        // put the file back on every path, including a throw, so one mutation
        // cannot leak into the next; a failed restore propagates, because the
        // temporary project can no longer be trusted
        writeFileSync(sourcePath, pristine)
      }

      const seconds = ((Date.now() - started) / 1000).toFixed(1)
      const covers = covering.get(entry.id).length
      results.push({ ...entry, outcome, detail, seconds, covering: covers, testsRun })
      console.log(
        `${entry.id.padEnd(28)} ${outcome.padEnd(9)} ${entry.expected.padEnd(9)} ` +
          `${String(covers).padStart(4)} test(s)  ${seconds}s`
      )
      if (detail) console.log(`  ${detail.replace(/\n/g, '\n  ')}`)
    }
  } finally {
    if (args.keep) {
      console.log(`\nkept: ${workDir}`)
      console.log(
        'the kept project is a copy of the working tree, so it holds any .env file - delete it when you are done'
      )
    } else {
      rmSync(workDir, { recursive: true, force: true })
    }
  }

  const { counts, unexpected } = summarise(results)
  console.log('')
  console.log(
    `killed ${counts.killed}, survived ${counts.survived}, invalid ${counts.invalid}, error ${counts.error}`
  )

  if (unexpected.length) {
    console.log(`outcomes that differ from the reviewed expectation: ${unexpected.join(', ')}`)
  } else {
    console.log('every outcome matches the reviewed expectation')
  }

  if (args.report) {
    writeFileSync(
      args.report,
      JSON.stringify(
        {
          target: targetName,
          serverUrl: target.serverUrl,
          appLoc,
          finishedAt: new Date().toISOString(),
          counts,
          unexpected,
          results
        },
        null,
        2
      )
    )
    console.log(`report: ${args.report}`)
  }

  process.exitCode = unexpected.length || counts.invalid || counts.error ? 1 : 0
}

function failedAssertions(report) {
  const descriptions = []
  for (const testTarget of report.sasjs_test_meta ?? []) {
    for (const test of testTarget.results ?? []) {
      const rows = Array.isArray(test.result) ? test.result : []
      for (const row of rows) {
        if (String(row.TEST_RESULT ?? '').toUpperCase() === 'FAIL') {
          descriptions.push(row.TEST_DESCRIPTION ?? 'unnamed assertion')
        }
      }
      if (!rows.length && String(test.result ?? '').toUpperCase() === 'FAIL') {
        descriptions.push('a test that failed without assertion rows')
      }
    }
  }
  return descriptions.length
    ? `failed: ${descriptions.join('; ')}`
    : 'the test failed without naming an assertion'
}

try {
  main()
} catch (err) {
  console.error(`\nERROR: ${err.message}`)
  process.exitCode = 2
}
