/*
 * Aggregate status variables for Rule 1; validate independently for Rule 2.
 * Rule 1: consecutive records with any 'N' within SUBJECT, both input lists.
 * Rule 2: strictly >40% 'N' visits per subject, procedure list only; Y wins within visit.
 * Inputs: CPDRV.x<dataset>; ordered by SUBJECT InstanceName FolderSeq.
 * SUBJECT is assumed character; EDIT must be an assigned output libref.
 */
%macro pd_no_edit(p_ds=, a_ds=, edit=, edit1=, edit2=);
    %local all_ds n_all i j ds ds_prefix varlist nvars stat_var
           is_proc list1 list2 k;

    %let all_ds=&p_ds &a_ds;
    %let n_all=%sysfunc(countw(&all_ds));
    %let list1=;
    %let list2=;

    %if &n_all = 0 %then %do;
        %put ERROR: Both input dataset lists are empty.;
        %return;
    %end;

    %do i=1 %to &n_all;
        %let ds=%scan(&all_ds, &i);
        %let ds_prefix=%scan(&ds, 1, _);
        %let varlist=;

        %if not %sysfunc(exist(cpdrv.x&ds)) %then %do;
            %put ERROR: Missing dataset cpdrv.x&ds..;
            %return;
        %end;

        proc contents data=cpdrv.x&ds
            out=work._pd_vars(keep=name type varnum) noprint;
        run;

        proc sql noprint;
            select name into :varlist separated by ' '
            from work._pd_vars
            where type=2
              and prxmatch("/^&ds_prefix.STAT(_.*)?_STD$/i", strip(name)) > 0
            order by varnum;
        quit;

        %let nvars=%sysfunc(countw(&varlist));
        %if &nvars = 0 %then %do;
            %put NOTE: No matching status variables in &ds..;
        %end;
        %else %do;
            proc sort data=cpdrv.x&ds out=work._pd_sorted;
                by SUBJECT InstanceName FolderSeq;
            run;

            %let is_proc=0;
            %do k=1 %to %sysfunc(countw(&p_ds));
                %if %upcase(&ds) = %upcase(%scan(&p_ds, &k)) %then
                    %let is_proc=1;
            %end;

            /* Any N wins across status variables on the current record. */
            data work._pd_sorted;
                set work._pd_sorted;
                length combined_stat $1;
                array stats {*} &varlist;
                combined_stat='';
                do _idx=1 to dim(stats);
                    if upcase(strip(stats[_idx]))='Y' then combined_stat='Y';
                    if upcase(strip(stats[_idx]))='N' then do;
                        combined_stat='N';
                        leave;
                    end;
                end;
                drop _idx;
            run;

            data work._pd_e1_&i;
                set work._pd_sorted;
                by SUBJECT InstanceName FolderSeq;
                length source_ds $32 variable $32 value $200 rule $40
                       prev_status $1;
                retain prev_status;
                if first.SUBJECT then call missing(prev_status);
                if combined_stat='N' and prev_status='N' then do;
                    source_ds="&ds";
                    variable='combined_stat';
                    value=combined_stat;
                    rule='CONSECUTIVE_N';
                    output;
                end;
                prev_status=combined_stat;
                keep source_ds SUBJECT InstanceName FolderSeq variable value rule;
            run;
            %let list1=&list1 work._pd_e1_&i;

            /* Rule 2 remains independent for each status variable. */
            %do j=1 %to &nvars;
                %let stat_var=%scan(&varlist, &j);

                %if &is_proc > 0 %then %do;
                    /* Y sorts ahead of N; retain one row per subject/visit. */
                    proc sort data=work._pd_sorted
                              out=work._pd_visit_&i._&j;
                        by SUBJECT InstanceName descending &stat_var;
                    run;

                    data work._pd_visit_&i._&j;
                        set work._pd_visit_&i._&j;
                        by SUBJECT InstanceName;
                        if first.InstanceName;
                    run;

                    proc sql;
                        create table work._pd_e2_&i._&j as
                        select "&ds" as source_ds length=32,
                               SUBJECT,
                               "&stat_var" as variable length=32,
                               "N_OVER_40_PERCENT" as rule length=40,
                               count(*) as total,
                               sum(upcase(strip(&stat_var))='N') as n_count,
                               calculated n_count / calculated total * 100
                                   as pct_n
                        from work._pd_visit_&i._&j
                        group by SUBJECT
                        having calculated pct_n > 40;
                    quit;
                    %let list2=&list2 work._pd_e2_&i._&j;
                %end;
            %end;
        %end;
    %end;

    %if %length(%superq(list1)) > 0 %then %do;
        data &edit..&edit1;
            set &list1;
        run;
    %end;
    %else %do;
        data &edit..&edit1;
            length source_ds $32 SUBJECT $200 InstanceName $200
                   FolderSeq 8 variable $32 value $200 rule $40;
            stop;
        run;
    %end;

    %if %length(%superq(list2)) > 0 %then %do;
        data &edit..&edit2;
            set &list2;
        run;
    %end;
    %else %do;
        data &edit..&edit2;
            length source_ds $32 variable $32 rule $40
                   total n_count pct_n 8;
            stop;
        run;
    %end;
%mend pd_no_edit;
