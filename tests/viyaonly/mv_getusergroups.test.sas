/**
  @file
  @brief Testing mv_getusergroups macro
  @details The current-user and unknown-user paths run with VARINITCHK=ERROR.
    A current user may legitimately have no memberships.

  <h4> SAS Macros </h4>
  @li mf_getuser.sas
  @li mf_getuniquelibref.sas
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

/* Occupy the first available ref so the tested macro must choose another. */
%let usergroups_reserved=%mf_getuniquelibref();
libname &usergroups_reserved (work);
%let usergroups_jsonref=%mf_getuniquelibref();
%mp_assertscope(SNAPSHOT)
%mv_getusergroups(user=%mf_getuser(), outds=work.usergroups)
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
%mv_getusergroups(user=no_such_user_sasjs_core, outds=work.unknown)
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
