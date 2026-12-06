/**
  @file
  @brief Returns 1 for digits 0-9 with an optional leading minus, else 0
  @details At least one digit is required. An empty argument or a minus sign
    alone returns 0. Decimals, exponents and other punctuation return 0.
    Normal SAS macro argument whitespace handling applies.

  If you'd like support for this, then do raise an issue (or even better, a
  pull request!)

  Usage:

      %put %mf_isint(1) returns 1;
      %put %mf_isint(1.1) returns 0;
      %put %mf_isint(%str(1,1)) returns 0;

  @param [in] arg input value to check

  @version 9.2
**/

%macro mf_isint(arg
)/*/STORE SOURCE*/;

  /* blank val is not an integer */
  %if "&arg"="" %then %do;0%return;%end;

  /* a minus without digits is not an integer */
  %if %length(%superq(arg))=1 %then %do;
    %if "%superq(arg)"="-" %then %do;0%return;%end;
  %end;

  /* remove minus sign if exists */
  %local val;
  %if "%substr(%str(&arg),1,1)"="-" %then %let val=%substr(%str(&arg),2);
  %else %let val=&arg;

  /* check remaining chars */
  %if %sysfunc(findc(%str(&val),,kd)) %then %do;0%end;
  %else %do;1%end;

%mend mf_isint;
