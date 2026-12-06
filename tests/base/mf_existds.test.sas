/**
  @file
  @brief Testing mf_existds macro

  <h4> SAS Macros </h4>
  @li mf_existds.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

data work.testme;
x=1;
run;

data work.testview / view=work.testview;
  set work.testme;
run;

%mp_assertscope(SNAPSHOT)
%put scope check:%mf_existds(work.testview);
%mp_assertscope(COMPARE,
  desc=Checking mf_existds scope with a view,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_existds(work.testme)=1),
  desc=Checking existing dataset exists,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_existds(work.try2testme)=0),
  desc=Checking non existing dataset does not exist,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_existds(work.testview)=1),
  desc=Checking an existing view exists,
  outds=work.test_results
)
