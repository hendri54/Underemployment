function run_nscg(yr :: Integer)
    ds = data_settings(:nscg);
    plot_defaults();
    fPath = joinpath(nscg_out_dir(yr, ds), "data_prep_log_$yr.txt");
    open(fPath, "w") do io
        df = prepare_nscg_data(yr, ds; io);
        nscg_stats(df, yr, ds; io);
    end
end

function prepare_nscg_data(yr :: Integer, ds; io = stdout)
    info_msg(io, "Preparing NSCG data for year $yr");
    df = read_nscg_data(yr, ds; io);
    df2 = nscg_derived_variables(df, yr, ds; io);
    nscg_filter_data!(df2, ds; io);
    return df2;
end

function read_nscg_data(yr :: Integer, ds; io = stdout)
    info_msg(io, "Reading NSCG data for year $yr");
    fn = nscg_data_file(yr, ds);
    @assert isfile(fn);
    tb = readstat(fn);
    df = DataFrame(tb);
    info_msg(io, "  " * format(nrow(df); commas = true) * " rows");
    return df;
end


## ----------  Derived variables

function nscg_derived_variables(df, yr :: Integer, ds; io = stdout)
    info_msg(io, "Constructing derived variables");
    df2 = DataFrame();
    df2.year = fill(yr, nrow(df));

    # Demographics
    df2.age = copy(df.age);
    df2[!, var_label(Gender)], df2.isMale = make_nscg_gender(df.gender);
    df2.weight = copy(df.wtsurvy);

    # Education
    df2.gradDegree = (df.dgrdg .> "1");

    # Current job
    df2.employed = (df.lfstat .== "1");
    df2.emsize = recode_emsize(df.emsize);
    df2.minorOccGroup = recode_minor_occ_group(df.n2ocprng);
    df2.majorOccGroup = recode_major_occ_group(df.n2ocprmg);
    df2.occup = recode_nscg_occup(df.n2ocpr);
    df2.earnings = recode_earnings(df.earn);
    df2.logEarnings = log.(df2.earnings);
    df2.weeksWorked = recode_weeks_worked(df.wkslyr);
    df2.weeklyWage = df2.earnings ./ df2.weeksWorked;
    df2.logWeeklyWage = log.(df2.weeklyWage);
    df2.hoursPerWeek = recode_hours_per_week(df.hrswk);

    for (earnVar, residVar) in [(LogEarnings, LogEarnResidual), (LogWeeklyWage, LogWageResidual)]
        mdl, idxV = nscg_earnings_regression(df2, earnVar, ds);
        df2[!, var_symbol(residVar)] = create_vector(Float64, nrow(df2));
        df2[idxV, var_symbol(residVar)] .= residuals(mdl);
    end

    # Underemployment
    df2[!, var_label(GradOccs)] = nscg_grad_occ(df2);
    df2.requireBA = nscg_require_ba(df); 
    df2.jobRelatedToDegree = recode_job_related_to_degree.(df.ocedrlp);

    # Job satisfaction
    df2.jobSatisfaction = recode_job_satisfaction(df.jobsatis);
    df2.jobSatisfactionSalary = recode_job_satisfaction(df.satsal);
    df2.jobSatisfactionSocial = recode_job_satisfaction(df.satsoc);
    df2.jobSatisfactionSecurity = recode_job_satisfaction(df.satsec);
    df2.jobSatisfactionChallenge = recode_job_satisfaction(df.satchal);
    df2.jobSatisfactionResponsibility = recode_job_satisfaction(df.satresp);
    df2.jobSatisfactionIndependence = recode_job_satisfaction(df.satind);
    df2.jobSatisfactionAdvancement = recode_job_satisfaction(df.satadv);
    df2.jobSatisfactionLocation = recode_job_satisfaction(df.satloc);

    # Courses at 2y colleges
    # comcoli, and timing variables that follow

    # spouse BA degree
    # spnat, spsoc, spot, spotv

    # parent ed
    # edmom, eddad

    # Degrees
    # bacarn - carnegie classification
    # nbamed - field of study
    return df2;
end


"""
Total labor earnings per year.
There are top codes, but very few (earnings > 800k). (2017)
"""
function recode_earnings(earn :: AbstractVector{<:Number})
    v = Vector{Union{Float64, Missing}}(earn);
    v[v .> 9999990] .= missing;
    return v;
end

"""
Weeks worked per year. Only asked if less than 52. So the missing value code 98 really means 52.
"""
function recode_weeks_worked(wkslyr :: AbstractVector{<:Number})
    @assert all(1 .<= wkslyr .<= 98)  "Unknown weeks worked per year: $(unique(wkslyr))";
    v = Vector{Float64}(wkslyr);
    v[v .== 98] .= 52;
    return v;
end

"""
Hours worked per week. 98 is missing.
"""
function recode_hours_per_week(hrswk :: AbstractVector{<:Number})
    @assert all(1 .<= hrswk .<= 98)  "Unknown hours worked per week: $(unique(hrswk))";
    v = Vector{Union{Float64, Missing}}(hrswk);
    v[v .>= 98] .= missing;
    return v;
end

"""
Is job related to degree? Somewhat or closely related is coded as true.
"""
function recode_job_related_to_degree(x :: AbstractString)
    if x == "L"
        return missing;
    elseif x == "3"
        return false;
    elseif x == "1"  ||  x == "2"
        return true;
    else
        error("Unknown job related to degree $x");
    end
end


function recode_job_satisfaction(x :: AbstractVector)
    recode_var(x, satisDict; tgType = Union{Missing, Int});
end

satisDict = Dict("1" => 1, "2" => 2, "3" => 3, "4" => 4, "L" => missing);
        

function recode_emsize(emsize)
    recode_var(emsize, dEmsize; tgType = Union{Missing, Int});
end

dEmsize = Dict(
    "1" => 10, "2" => 24, "3" => 99, "4" => 499, "5" => 999, 
    "6" => 4999, "7" => 24999, "8" => 25000, "L" => missing);

function recode_nscg_occup(n2ocpr)
    return parse_to_ints(n2ocpr);
end

function make_nscg_gender(gender)
    isMaleV = (gender .== "M");
    v = recode_var(gender, nscg_gender_codes();  tgType = Union{Missing, String});
    return categorical(v), isMaleV
end

nscg_gender_codes() = Dict("M" => MaleLabel, "F" => FemaleLabel);


"""
Grad occ status based on inspection of occ codes.
"""
function nscg_grad_occ(df)
    majorGroupV = df.majorOccGroup;
    minorGroupV = df.minorOccGroup;
    occV = df.occup;

    n = length(majorGroupV);
    v = create_vector(Bool, n);
    for j = 1 : n
        majorGroup = majorGroupV[j];
        minorGroup = minorGroupV[j];
        occ = occV[j];
        if ismissing(majorGroup) || ismissing(minorGroup) || ismissing(occ)
            v[j] = missing;
        elseif 1 <= majorGroup <= 5
            v[j] = true;
        elseif majorGroup == 6
            if minorGroup == 61
                v[j] = missing;
            else
                v[j] = true;
            end
        elseif majorGroup == 7
            if minorGroup ∈ (71, 72, 73, 74)
                v[j] = true;
            elseif minorGroup ∈ (75, 77)
                v[j] = missing;
            elseif minorGroup == 76
                v[j] = false;
            elseif minorGroup == 78
                if occ == 783000
                    v[j] = missing;
                elseif occ ∈ (781200, 781300)
                    v[j] = true;
                else
                    v[j] = false;
                end
            else
                error("Unknown minor group $minorGroup");
            end
        else
            error("Unknown major group $majorGroup");
        end
    end

    v2 = categorical(recode_var(v, nscg_gradocc_dict()));
    return v2
end

nscg_gradocc_dict() = Dict(true => GradOccLabel, false => NonGradOccLabel, missing => missing);


function recode_major_occ_group(v)
    @assert sort(unique(v)) == string.(1 : 8)  "Unknown major group codes: $(unique(v))";
    vOut = parse_to_ints(v);
    vOut[vOut .== 8] .= missing;
    return vOut;
end

function recode_minor_occ_group(v)
    vOut = parse_to_ints(v);
    @assert all(11 .<= vOut .<= 98)  "Unknown minor group codes: $(unique(v))";
    vOut[vOut .> 78] .= missing;
    return vOut;
end

"""
Does job Require BA in any field? Based on 3 questions.
"""
function nscg_require_ba(df)
    v = recode_y_n_l(df.mgrnat) .| recode_y_n_l(df.mgrsoc) .| recode_y_n_l(df.mgroth);
    return v;
end


"""
Recode a variable that takes values "Y", "N", or "L" to a boolean. "L" is missing.
"""
function recode_y_n_l(v :: AbstractVector{<:AbstractString})
    recode_var(v, y_n_l_dict(); tgType = Union{Missing, Bool});
end

y_n_l_dict() = Dict("Y" => true, "N" => false, "L" => missing);


## ----------  Filtering

function nscg_filter_data!(df, ds; io = stdout)
    info_msg(io, "Filtering data");
    apply_filter_fct!(df, dfRow -> nscg_should_drop_row(dfRow, ds));
    @assert nrow(df) > 10_000  "Too few observations: $(nrow(df))";
    # drop_df_variables!(df, (
    #     :classwly, :earnwt, :educ, :incwage, :labforce, :wkswork2, :disabwrk, :uhrsworkly
    #     ));
end

function nscg_should_drop_row(dfRow, ds)
    toDrop = false;
    if (dfRow.age < ds.minAge) || (dfRow.age > ds.maxAge)
        toDrop = true;
    elseif ismissing(dfRow.gradDegree)
        toDrop = true;
    elseif ismissing(dfRow.employed)  ||  (!dfRow.employed)
        toDrop = true;
    elseif out_of_bounds(dfRow.weeksWorked, ds.minWeeksWorked, ds.maxWeeksWorked)
        toDrop = true;
    elseif out_of_bounds(dfRow.hoursPerWeek, ds.minHoursPerWeek, ds.maxHoursPerWeek)
        toDrop = true;
        # hard coded bounds +++++
    elseif out_of_bounds(dfRow.earnings, 5000.0, 9_999_990.0)
        toDrop = true;
    elseif out_of_bounds(dfRow.weeklyWage, 1.0, 9_999_990.0)
        toDrop = true;
    elseif ds.menOnly && (get_var(dfRow, Gender) != MaleLabel)
        toDrop = true;
    end
    return toDrop
end

function out_of_bounds(x :: Number, lb, ub)
    return !(lb <= x <= ub);
end

function out_of_bounds(x :: Missing, lb, ub)
    return true
end



## ----------  Occupation crosswalk

"""
Construct crosswalk from NSF occ codes to Census occ1990 codes.
"""
function make_nsf_census_crosswalk(yr :: Integer, ds; io = stdout)
    nsfOcc90Df = read_nscg_census_nsf(ds; io);
    # select!(nsfOcc90Df, "nsf_census_uniform", "nsf_code", "occ1990_name", "occ1990_code", "occ_cat");
    dfYr = read_nscg_crosswalk(ds, yr; io);
    select!(dfYr, "nsf_code", "nscg_code");
    leftjoin!(nsfOcc90Df, dfYr; on = "nsf_code");
    return nsfOcc90Df
end

function read_nscg_crosswalk(ds, yr; io = stdout)
    fn = nscg_crosswalk_fn(yr, ds);
    @assert isfile(fn);
    tb = readstat(fn);
    df = DataFrame(tb);
    rename!(df, "occupation_code_bc" => "nscg_code");
    df.nsf_code = parse_to_ints(df.nsf_code);
    info_msg(io, "  " * format(nrow(df); commas = true) * " rows");
    return df
end

"""
Read crosswalk from Census occ1990 to authors' arbitrary NSF occ codes.
"""
function read_nscg_census_nsf(ds; io = stdout)
    fn = nscg_census_nsf_fn(ds);
    @assert isfile(fn);
    tb = readstat(fn);
    df = DataFrame(tb);
    df.nsf_code = parse_to_ints(df.nsf_code);
    info_msg(io, "  " * format(nrow(df); commas = true) * " rows");
    return df
end


## ----------  Data files

nscg_base_dir(ds) = joinpath(BaseDir, "nscg");
nscg_case_dir(ds) = joinpath(nscg_base_dir(ds), string(ds.name));
nscg_crosswalk_dir(ds) = joinpath(nscg_base_dir(ds), "194245-V3");
nscg_crosswalk_fn(yr, ds) = joinpath(nscg_crosswalk_dir(ds), "nscg$(yr)_nsf_crosswalk.dta");
nscg_census_nsf_fn(ds) = joinpath(nscg_crosswalk_dir(ds), "census_nsf_crosswalk.dta");

function nscg_data_dir(yr, ds) 
    joinpath(nscg_base_dir(ds), "pcg$(nscg_2digit_year(yr))public");
end

function nscg_data_file(yr, ds)
    joinpath(nscg_data_dir(yr, ds), "epcg$(nscg_2digit_year(yr)).dta");
end

function nscg_out_dir(yr, ds)
    joinpath(nscg_case_dir(ds), "out$(yr)");
end

function nscg_diagnostics_dir(yr, ds)
    joinpath(nscg_out_dir(yr, ds), "diagnostics");
end

function nscg_2digit_year(yr :: Integer)
    if yr > 2000
        fileYr = yr - 2000;
    else
        error("Year $yr not supported");
    end
    return fileYr;
end


job_satisfaction_vars() = [:jobSatisfaction, :jobSatisfactionSalary, :jobSatisfactionSocial,     
    :jobSatisfactionSecurity, :jobSatisfactionChallenge, :jobSatisfactionResponsibility, :jobSatisfactionIndependence, :jobSatisfactionAdvancement, :jobSatisfactionLocation];

# ------------