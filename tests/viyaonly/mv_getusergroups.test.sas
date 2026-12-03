/**
  @file
  @brief Testing mv_getusergroups macro
  @details The current-user and unknown-user paths run with VARINITCHK=ERROR.
    A current user may legitimately have no memberships.

  <h4> SAS Macros </h4>
  @li mf_getuser.sas
  @li mf_getuniquefileref.sas
  @li mf_getuniquelibref.sas
  @li mf_nobs.sas
  @li mv_getusergroupsparse.sas
  @li mp_assert.sas
  @li mp_assertdsobs.sas
  @li mp_assertmodel.sas
  @li mp_assertscope.sas
  @li mv_getusergroups.sas

**/

/* The JSON engine creates globals named for its allocated libref. */
%macro usergroups_scope_compare(desc=,json_libref=);
  %local json_globals;
  %let json_globals=;
  proc sql noprint;
    select distinct name into :json_globals separated by ' '
    from dictionary.macros
    where scope='GLOBAL'
      and upcase(scan(strip(name),1,'_'))=upcase(symget('json_libref'))
      and countw(strip(name),'_')=2
      and prxmatch('/^JAD(P\d+LEN|PNUM|VLEN)$/i',scan(strip(name),2,'_'));
  quit;
  %mp_assertscope(COMPARE,ignorelist=&json_globals
    ,desc=&desc,outds=work.test_results)
%mend usergroups_scope_compare;

/* Define the expected model independently of the macro output. */
data work.usergroupsmodel;
  length version 8 id $256 implicit 8 name $256 providerId $32;
  call missing(of _all_);
  stop;
run;

/* Make this regression independent of the surrounding session options. */
/* Occupy the first available ref so the tested macro must choose another. */
%let usergroups_reserved=%mf_getuniquelibref();
libname &usergroups_reserved (work);
%let usergroups_jsonref=%mf_getuniquelibref();
%let usergroups_varinitchk=%sysfunc(getoption(varinitchk,keyword));
%mp_assertscope(SNAPSHOT)
options varinitchk=error;
%mv_getusergroups(user=%mf_getuser(), outds=work.usergroups)
options &usergroups_varinitchk;
%mp_assert(iftrue=(&SYS_PROCHTTP_STATUS_CODE=200),
  desc=Current-user request returns HTTP 200,
  outds=work.test_results
)
%mp_assert(iftrue=(&syscc=0),
  desc=Current-user call succeeds with VARINITCHK ERROR,
  outds=work.test_results
)
%usergroups_scope_compare(desc=mv_getusergroups does not leak scope,
  json_libref=&usergroups_jsonref)
libname &usergroups_reserved clear;

%mp_assert(
  iftrue=(%sysfunc(exist(work.usergroups))=1),
  desc=Check the user groups dataset was created,
  outds=work.test_results
)

/* Check the complete output model, including the absence of extra columns. */
%mp_assertmodel(work.usergroups,base=work.usergroupsmodel,
  desc=The listing matches the documented model,
  outds=work.test_results
)
proc sql noprint;
  select count(*) into :missing_group_names trimmed
  from work.usergroups
  where missing(name);
quit;
%mp_assert(
  iftrue=(&missing_group_names=0),
  desc=All listed groups have a name,
  outds=work.test_results
)

/* a user the server does not know - the macro answers with the documented
  columns and zero rows rather than failing on the 404 body */
%mp_assertscope(SNAPSHOT)
options varinitchk=error;
%mv_getusergroups(user=no_such_user_sasjs_core, outds=work.unknown)
options &usergroups_varinitchk;
%mp_assert(iftrue=(&syscc=0),
  desc=Unknown-user call succeeds with VARINITCHK ERROR,
  outds=work.test_results
)
%mp_assertscope(COMPARE,
  desc=mv_getusergroups does not leak scope on an unknown user,
  outds=work.test_results
)
%mp_assert(iftrue=(&SYS_PROCHTTP_STATUS_CODE=404),
  desc=Unknown-user request returns HTTP 404,
  outds=work.test_results
)
%mp_assertdsobs(work.unknown,
  desc=Check an unknown user returns no rows,
  test=EMPTY,
  outds=work.test_results
)
%mp_assertmodel(work.unknown,base=work.usergroupsmodel,
  desc=An unknown user answers the documented model,
  outds=work.test_results
)

/* Exercise the same JSON parsing path with deterministic response bodies. */
%macro usergroups_fixtures();
  %local fref jsonref fixture_bad original_option reserved1 reserved2;
  %let reserved1=%mf_getuniquelibref();
  libname &reserved1 (work);
  %let reserved2=%mf_getuniquelibref();
  libname &reserved2 (work);
  %let fref=%mf_getuniquefileref();
  %let original_option=%sysfunc(getoption(varinitchk,keyword));
  data _null_;
    file &fref;
    put '{"items":[{"version":1,"id":"alpha","implicit":0,'
      '"name":"Alpha Group","providerId":"ldap","extra":"ignored"},'
      '{"version":1,"id":"blank","implicit":1,"name":"",'
      '"providerId":"ldap"}]}';
  run;
  %let jsonref=%mf_getuniquelibref();
  %mp_assertscope(SNAPSHOT)
  options varinitchk=error;
  %mv_getusergroupsparse(&fref,status=200,outds=work.fixture_populated)
  options &original_option;
  %usergroups_scope_compare(desc=Populated parser does not leak scope,
    json_libref=&jsonref)
  %mp_assertmodel(work.fixture_populated,base=work.usergroupsmodel,
    desc=Populated fixture has the documented model,outds=work.test_results)
  %mp_assert(iftrue=(%mf_nobs(work.fixture_populated)=1),
    desc=Populated fixture retains one named membership,outds=work.test_results)
  proc sql noprint;
    select count(*) into :fixture_bad trimmed from work.fixture_populated
    where version ne 1 or id ne 'alpha' or implicit ne 0 or
      name ne 'Alpha Group' or providerId ne 'ldap';
  quit;
  %mp_assert(iftrue=(&fixture_bad=0 and %mf_nobs(work.fixture_populated)=1),
    desc=Populated fixture preserves all membership values,
    outds=work.test_results)

  data _null_;
    file &fref;
    put '{"items":[]}';
  run;
  %let jsonref=%mf_getuniquelibref();
  %mp_assertscope(SNAPSHOT)
  options varinitchk=error;
  %mv_getusergroupsparse(&fref,status=200,outds=work.fixture_empty)
  options &original_option;
  %usergroups_scope_compare(desc=Empty parser does not leak scope,
    json_libref=&jsonref)
  %mp_assert(iftrue=(&syscc=0),
    desc=Empty fixture succeeds with VARINITCHK ERROR,outds=work.test_results)
  %mp_assertmodel(work.fixture_empty,base=work.usergroupsmodel,
    desc=Empty fixture has the documented model,outds=work.test_results)
  %mp_assertdsobs(work.fixture_empty,test=EMPTY,
    desc=Empty fixture returns zero rows,outds=work.test_results)
  filename &fref clear;
  libname &reserved2 clear;
  libname &reserved1 clear;
%mend usergroups_fixtures;
%usergroups_fixtures()
