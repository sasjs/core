/**
  @file
  @brief Testing mv_getusergroups macro

  <h4> SAS Macros </h4>
  @li mf_existvar.sas
  @li mf_getuser.sas
  @li mf_nobs.sas
  @li mp_assert.sas
  @li mp_assertdsobs.sas
  @li mp_assertscope.sas
  @li mv_getusergroups.sas

**/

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
%mp_assert(
  iftrue=(%mf_existvar(work.usergroups,id)>0),
  desc=Check the dataset carries an id column
)

/* the documented model is due on every path, so a caller can rename or keep
  these columns whatever the answer holds - a user with no memberships gets an
  ITEMS table carrying ordinal columns alone, and a listing built from it
  without the explicit columns leaves them uninitialized */
%mp_assert(
  iftrue=(%mf_existvar(work.usergroups,name)>0),
  desc=Check the listing carries a name column
)
%mp_assert(
  iftrue=(%mf_existvar(work.usergroups,providerId)>0),
  desc=Check the listing carries a providerId column
)
%mp_assert(
  iftrue=(%mf_existvar(work.usergroups,implicit)>0),
  desc=Check the listing carries an implicit column
)
%mp_assert(
  iftrue=(%mf_existvar(work.usergroups,ordinal_items)>0),
  desc=Check the listing carries the ordinal columns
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
%mp_assert(
  iftrue=(%mf_existvar(work.unknown,providerId)>0),
  desc=Check the unknown-user listing carries a providerId column
)
%mp_assert(
  iftrue=(%mf_existvar(work.unknown,implicit)>0),
  desc=Check the unknown-user listing carries an implicit column
)
