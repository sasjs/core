/**
  @file
  @brief Testing mf_getvalue macro

  <h4> SAS Macros </h4>
  @li mf_getvalue.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

data work.test_data;
  j = "A";
  do i = 1 to 10;
    output;
  end;
  stop;
run;

/* - Test 1 -
  Get value from default first observation.
  No filter.
*/
%mp_assertscope(SNAPSHOT)
%let test_value=%mf_getvalue(work.test_data,i);
%mp_assertscope(COMPARE,ignorelist=test_value)

%mp_assert(
  iftrue=(&test_value=1 and &syscc eq 0),
  desc=Basic test fetching value from default first obs,
  outds=work.test_results
)

/* - Test 2 -
  Get value from 10th observation.
  No filter.
*/
%let test_value=%mf_getvalue(work.test_data,i,fetchobs=10);
%mp_assert(
  iftrue=(&test_value=10 and &syscc eq 0),
  desc=Test fetching value from specifically the 10th row,
  outds=work.test_results
)

/* - Test 3 -
  Get value from default first observation.
  With filter.
*/
%let test_value=%mf_getvalue(work.test_data,i,filter=(i>4));
%mp_assert(
  iftrue=(&test_value=5 and &syscc eq 0),
  desc=Test fetching value from default row of filtered data,
  outds=work.test_results
)

/* - Test 4 -
  Get value from specified observation.
  With filter.
*/
%let test_value=%mf_getvalue(work.test_data,i,filter=(i>4),fetchobs=5);
%mp_assert(
  iftrue=(&test_value=9 and &syscc eq 0),
  desc=Test fetching value from 5th row of filtered data,
  outds=work.test_results
)

/* - Test 5 -
  Get numeric value from default observation.
  Filter removes all rows. This simulates providing an empty dataset
  or specifying an observation number beyond the set returned by the filter.
  Default warn parameter setting avoids raising a w@rning.
*/
%let test_value=%mf_getvalue(work.test_data,i,filter=(i>10));
%mp_assert(
  iftrue=(&test_value=. and &syscc eq 0),
  desc=Test fetching value from 1st row of empty (filtered) data,
  outds=work.test_results
)

/* - Test 6 -
  Get numeric from default observation.
  Filter removes all rows. This simulates providing an empty dataset
  or specifying an observation number beyond the set returned by the filter.
  Explicitly raise a w@rning when reading past end of data.
*/
%let test_value=%mf_getvalue(work.test_data,i,filter=(i>10),warn=1);
%mp_assert(
  iftrue=(&test_value=. and &syscc eq 4),
  desc=Test fetching value from 1st row of empty (filtered) data,
  outds=work.test_results
)

%let syscc=0;

/* - Test 7 -
  Get character value from default observation.
  Filter removes all rows. This simulates providing an empty dataset
  or specifying an observation number beyond the set returned by the filter.
  Default warn parameter setting avoids raising a w@rning.
*/
%let test_value=%mf_getvalue(work.test_data,j,filter=(i>10));
%mp_assert(
  iftrue=(&test_value=%str() and &syscc eq 0),
  desc=Test fetching value from 1st row of empty (filtered) data,
  outds=work.test_results
)

/* - Test 8 -
  Get character value from default observation.
  Filter removes all rows. This simulates providing an empty dataset
  or specifying an observation number beyond the set returned by the filter.
  Explicitly raise a w@rning when reading past end of data.
*/
%let test_value=%mf_getvalue(work.test_data,j,filter=(i>10),warn=1);
%mp_assert(
  iftrue=(&test_value=%str() and &syscc eq 4),
  desc=Test fetching value from 1st row of empty (filtered) data,
  outds=work.test_results
)
%let syscc=0;

/* - Test 9 -
  Get character value from default observation.
  Ensure that the returned value is sourced from the input data set or set to
  missing. Prevent accidentally returning value from a global macro variable
  with the same name as the requested column.
  Filter removes all rows. This simulates providing an empty dataset
  or specifying an observation number beyond the set returned by the filter.
*/
%let j = Z;
%let test_value=%mf_getvalue(work.test_data,j,filter=(i>10));
%mp_assert(
  iftrue=(&test_value eq %str()),
  desc=%sysfunc(
    compbl(
      Test fetching value from an empty (filtered) input with
      a column name identical to an existing global macrovariable.
    )
  ),
  outds=work.test_results
)
%let syscc=0;
%symdel j / nowarn;

/* - Test 10 -
  Get character value from default observation.
  Value contains valid SAS macro code.
  Ensure the value is returned verbatim and _not_ evaluated first.
*/
%macro mf_getvalue_probe();
  %global mf_getvalue_expanded;
  %let mf_getvalue_expanded=1;
  EXPANDED
%mend mf_getvalue_probe;

%let mf_getvalue_expanded=0;
data work.test_data2;
  length val1 $200;
  val1 = '%mf_getvalue_probe()';
run;

%mp_assertscope(SNAPSHOT)
%let test_value=%mf_getvalue(work.test_data2,val1);
%mp_assertscope(COMPARE,
  desc=Quoted value does not leak macro variables,
  ignorelist=test_value,
  outds=work.test_results
)
%let mf_getvalue_length=%length(%superq(test_value));
data _null_;
  length actual $32767;
  actual=symget('test_value');
  call symputx('mf_getvalue_matches',
    actual='%mf_getvalue_probe()' and lengthn(actual)=20,'g');
run;
%mp_assert(
  iftrue=(&mf_getvalue_matches=1 and &mf_getvalue_expanded=0
    and &mf_getvalue_length=20),
  desc=Returned macro syntax remains literal and is not executed,
  outds=work.test_results
)
%symdel mf_getvalue_expanded mf_getvalue_matches mf_getvalue_length / nowarn;

/* Character padding and macro-special characters remain data. */
data work.getvalue_cases;
  length id 8 val $200;
  id=1; val='  leading'; output;
  id=2; val='plain'; output;
  id=3; val='&not_a_defined_variable'; output;
  id=4; val="O'Brien, (test)"; output;
  id=5; val=' '; output;
run;
%macro getvalue_cases();
  %local i actual_len ok;
  %do i=1 %to 5;
    %let test_value=%mf_getvalue(work.getvalue_cases,val,fetchobs=&i);
    %let actual_len=%length(%superq(test_value));
    data _null_;
      set work.getvalue_cases(firstobs=&i obs=&i);
      length actual $32767;
      actual=symget('test_value');
      call symputx('ok',actual=trim(val) and
        input(symget('actual_len'),best32.)=lengthn(val),'l');
    run;
    %mp_assert(iftrue=(&ok=1),desc=Character value case &i,
      outds=work.test_results)
  %end;
%mend getvalue_cases;
%getvalue_cases()

data work.getvalue_numeric;
  val=-12;
run;
%let test_value=%mf_getvalue(work.getvalue_numeric,val);
%let getvalue_numeric_eval=%eval(&test_value+1);
%mp_assert(iftrue=(&getvalue_numeric_eval=-11),
  desc=Negative numeric result works in macro expressions,
  outds=work.test_results
)
%symdel getvalue_numeric_eval / nowarn;

/* Trusted syntax may be explicitly unquoted for macro or SAS code. */
data work.getvalue_syntax;
  length expr literal $40;
  expr='3+2';
  literal="'hello world'";
run;
%let getvalue_expr=%mf_getvalue(work.getvalue_syntax,expr);
%let getvalue_eval=%eval(%unquote(&getvalue_expr));
%mp_assert(iftrue=(&getvalue_eval=5),
  desc=Unquoted character result works in macro expressions,
  outds=work.test_results
)
%let getvalue_literal=%mf_getvalue(work.getvalue_syntax,literal);
data work.getvalue_generated;
  length val $11;
  val=%unquote(&getvalue_literal);
run;
data _null_;
  set work.getvalue_generated;
  call symputx('getvalue_literal_ok',val='hello world','g');
run;
%mp_assert(iftrue=(&getvalue_literal_ok=1),
  desc=Unquoted character result works in generated SAS code,
  outds=work.test_results
)
%symdel getvalue_expr getvalue_eval getvalue_literal
  getvalue_literal_ok / nowarn;
