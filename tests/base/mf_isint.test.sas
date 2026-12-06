/**
  @file
  @brief Testing mf_isint macro

  <h4> SAS Macros </h4>
  @li mf_isint.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

%mp_assert(
  iftrue=(
    "%mf_isint(1)"="1"
  ),
  desc=Checking basic mf_isint(1),
  outds=work.test_results
)

%mp_assert(
  iftrue=(
    "%mf_isint(123)"="1"
  ),
  desc=Checking a multi-digit integer,
  outds=work.test_results
)

%mp_assert(
  iftrue=(
    "%mf_isint(1.1)"="0"
  ),
  desc=Checking basic mf_isint(1.1),
  outds=work.test_results
)

%mp_assert(
  iftrue=(
    "%mf_isint(12a)"="0"
  ),
  desc=Reject letters in an integer,
  outds=work.test_results
)

%mp_assert(
  iftrue=(
    "%mf_isint(-12a)"="0"
  ),
  desc=Reject letters after a minus sign,
  outds=work.test_results
)

%mp_assert(
  iftrue=(
    "%mf_isint(-1)"="1"
  ),
  desc=Checking mf_isint(-1),
  outds=work.test_results
)

%mp_assert(
  iftrue=(
    "%mf_isint()"="0"
  ),
  desc=Checking mf_isint(),
  outds=work.test_results
)

%mp_assert(
  iftrue=(
    "%mf_isint(-)"="0"
  ),
  desc=Reject a minus sign without digits,
  outds=work.test_results
)

%mp_assert(
  iftrue=("%mf_isint(0)"="1"),
  desc=Accept zero,
  outds=work.test_results
)
%mp_assert(
  iftrue=("%mf_isint(-0)"="1"),
  desc=Accept negative zero,
  outds=work.test_results
)
%mp_assert(
  iftrue=("%mf_isint(-123)"="1"),
  desc=Accept multiple negative digits,
  outds=work.test_results
)
%mp_assert(
  iftrue=("%mf_isint(--)"="0"),
  desc=Reject multiple minus signs,
  outds=work.test_results
)
%mp_assert(
  iftrue=("%mf_isint(1-2)"="0"),
  desc=Reject an embedded minus,
  outds=work.test_results
)
%mp_assert(
  iftrue=("%mf_isint(%str(1,1))"="0"),
  desc=Reject a macro quoted comma,
  outds=work.test_results
)
%mp_assert(
  iftrue=("%mf_isint(%str(,))"="0"),
  desc=Reject a single macro quoted comma,
  outds=work.test_results
)
%mp_assert(
  iftrue=("%mf_isint(%str(-))"="0"),
  desc=Reject a macro quoted lone minus,
  outds=work.test_results
)

%let val=caller sentinel;
%mp_assertscope(SNAPSHOT)
%put NOTE: Scope check result %mf_isint(-123);
%mp_assertscope(COMPARE,
  desc=mf_isint does not leak macro variables,
  outds=work.isint_scope
)
%let isint_scope_result=;
data _null_;
  set work.isint_scope;
  call symputx('isint_scope_result',test_result);
run;
%mp_assert(
  iftrue=("&isint_scope_result"="PASS"),
  desc=mf_isint does not leak macro variables,
  outds=work.test_results
)
