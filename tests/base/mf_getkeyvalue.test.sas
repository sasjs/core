/**
  @file
  @brief Testing mf_getkeyvalue macro

  <h4> SAS Macros </h4>
  @li mf_getkeyvalue.sas
  @li mp_setkeyvalue.sas
  @li mp_assert.sas
  @li mp_assertscope.sas

**/

%mp_setkeyvalue(provnum,22,type=N)
%mp_setkeyvalue(provchar,somevalue,type=C)

/* the same key holds a different value here, so a read that ignores libds
  returns the wrong one */
%mp_setkeyvalue(provnum,99,type=N,libds=work.kv_other)

%mp_setkeyvalue(handlekey,5,type=N,libds=work.kv_handles)

/* caller variables that share a name with the macro's locals must survive the
  call - a local that loses its declaration overwrites them instead */
%let ds=keep me;
%let dsid=keep me;
%let valc=keep me;
%let valn=keep me;
%let type=keep me;
%let rc=keep me;

%mp_assertscope(SNAPSHOT)
%put scope check:%mf_getkeyvalue(provnum);
%mp_assertscope(COMPARE,
  desc=Checking that mf_getkeyvalue does not leak scope,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_getkeyvalue(provnum)=22),
  desc=Checking that a numeric value is returned for a numeric key,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%sysfunc(strip(%mf_getkeyvalue(provchar)))=somevalue),
  desc=Checking that a character value is returned for a character key,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%mf_getkeyvalue(provnum,libds=work.kv_other)=99),
  desc=Checking that the value is read from the dataset named in libds,
  outds=work.test_results
)

/* a key that is not there returns nothing, rather than a value the caller
  could mistake for a stored one */
%mp_assert(
  iftrue=("%mf_getkeyvalue(nosuchkey)"=""),
  desc=Checking that a missing key returns nothing,
  outds=work.test_results
)

/* a dataset that is still open cannot be renamed, so a rename that succeeds
  shows the macro released the dataset it read */
%put handle check:%mf_getkeyvalue(handlekey,libds=work.kv_handles);

%mp_assert(
  iftrue=(%sysfunc(rename(work.kv_handles,kv_released,data))=0),
  desc=Checking that the dataset is released after the read,
  outds=work.test_results
)
