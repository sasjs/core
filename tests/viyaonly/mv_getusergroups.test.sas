/**
  @file
  @brief Testing mv_getusergroups macro
  @details The populated and unknown-user paths have assertions here. The empty
    memberships branch needs an account without memberships and is not covered
    by these integration tests.

  <h4> SAS Macros </h4>
  @li mf_getuser.sas
  @li mf_nobs.sas
  @li mf_existvar.sas
  @li mp_assert.sas
  @li mp_assertdsobs.sas
  @li mp_assertmodel.sas
  @li mp_assertscope.sas
  @li mv_getusergroups.sas

**/

/* Define the expected model independently of the macro output. */
data work.usergroupsmodel;
  length version 8 id $256 implicit 8 name $256 providerId $32;
  call missing(of _all_);
  stop;
run;

%mp_assertscope(SNAPSHOT)
%mv_getusergroups(user=%mf_getuser(), outds=work.usergroups)
%mp_assertscope(COMPARE,
  desc=mv_getusergroups does not leak scope,
    ignorelist=MC0_JADP1LEN MC0_JADP2LEN MC0_JADP3LEN MC0_JADPNUM MC0_JADVLEN,
  outds=work.test_results
)

%mp_assert(
  iftrue=(%sysfunc(exist(work.usergroups))=1),
  desc=Check the user groups dataset was created
)
%mp_assert(
  iftrue=(%mf_nobs(work.usergroups)>0),
  desc=Check the user belongs to at least one group
)
/* Other fields supplied by the API remain supported; check the core model
  separately from the explicit absence of JSON engine ordinal columns. */
%mp_assert(
  iftrue=(%mf_existvar(work.usergroups,ordinal_root)=0 and
    %mf_existvar(work.usergroups,ordinal_items)=0),
  desc=The listing excludes JSON engine ordinal columns,
  outds=work.test_results
)
data work.usergroups_core;
  set work.usergroups(keep=version id implicit name providerId);
run;
%mp_assertmodel(work.usergroups_core,base=work.usergroupsmodel,
  desc=The listing contains the documented field model,
  outds=work.test_results
)

/* a user the server does not know - the macro answers with the documented
  columns and zero rows rather than failing on the 404 body */
%mp_assertscope(SNAPSHOT)
%mv_getusergroups(user=no_such_user_sasjs_core, outds=work.unknown)
%mp_assertscope(COMPARE,
  desc=mv_getusergroups does not leak scope on an unknown user,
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
