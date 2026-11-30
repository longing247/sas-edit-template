/* Merge two datasets with unique, nonmissing subject IDs.
   Datetime variables must be numeric SAS datetime values.
   Subject variables must have matching types.
   Retains all subjects; ties favor A when present.
   Output: subject, latest_dtm, source (A/B).
*/
%macro merge_latest_datetime(
    ds1=,
    ds2=,
    out=,
    subject=subject,
    dtm1=,
    dtm2=
);
    proc sql;
        create table &out as
        select
            coalesce(a.&subject, b.&subject)
                as &subject,
            max(a.&dtm1, b.&dtm2)
                as latest_dtm format=datetime20.,
            case
                when missing(a.&subject) then 'B'
                when missing(b.&subject) then 'A'
                when missing(a.&dtm1)
                     and not missing(b.&dtm2) then 'B'
                when missing(b.&dtm2) then 'A'
                when a.&dtm1 >= b.&dtm2 then 'A'
                else 'B'
            end as source
        from &ds1 as a
        full join &ds2 as b
            on a.&subject = b.&subject;
    quit;
%mend merge_latest_datetime;

/* Example:
%merge_latest_datetime(
    ds1=work.dataset_a,
    ds2=work.dataset_b,
    out=work.want,
    subject=usubjid,
    dtm1=start_dtm,
    dtm2=end_dtm
);
*/
