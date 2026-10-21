function nscg_stats(df, yr, ds; io = stdout)
    nscg_histograms(df, yr,ds; io);
    nscg_ue_regressions(df, ds; io);
    nscg_ue_stats(df, ds; io);
end


"""
Histograms of variables. To visually check the data.
"""
function nscg_histograms(df, yr, ds; io = stdout)
    df.logEmsize = log.(df.emsize);
    for varName in (:age, :logEmsize, job_satisfaction_vars()...)
        save_histogram(df, varName, :weight, ds; 
            fDir = nscg_diagnostics_dir(yr, ds),
            yLabel = string(varName));
    end
end


"""
Regressions earnings and job satisfaction on UE indicators.
"""
function nscg_ue_regressions(df, ds; io = stdout)
    lhsVarV = [
        var_symbol(LogWageResidual), 
        :jobSatisfaction
    ];

    for lhsVar in lhsVarV
        println(io, "\nOutcome regression for $lhsVar");
        @assert var_label(lhsVar) in names(df)  "Not found: $(var_label(lhsVar))";
        mdl, _ = nscg_outcome_regression(df, lhsVar, ds;
            regrNameV = [:age, :gender, :gradDegree, :jobRelatedToDegree, GradOccs, RequireBA]);
        println(io, mdl);
        println(io, "\n");
    end
end


## --------  Outcome regression

"""
Earnings or wage regression. Intended to construct residuals.
"""
function nscg_earnings_regression(df, earnVar, ds)
    mdl, idxV = nscg_outcome_regression(df, earnVar, ds;
        regrNameV = [:age, :gender, :gradDegree]);
    return mdl, idxV
end

"""
Regress lhsVar on regrNameV.
Return the model and the indices of the rows to keep.
"""
function nscg_outcome_regression(dfRegr, lhsVar, ds;
        regrNameV = [:age, :gender, :gradDegree, :jobRelatedToDegree, GradOccs, RequireBA])
    
    idxV = find_rows_to_keep(dfRegr, regrNameV, lhsVar);
    @assert length(idxV) > 50;
    dfRegr = dfRegr[idxV, :];
    @assert check_regressors(dfRegr, regrNameV);
    isValid, msg = check_regressor(dfRegr, lhsVar);
    @assert isValid  "Invalid regressor: $(var_label(lhsVar))  $msg";
    cDict = make_contrasts_dict(regrNameV);

    rhs = ConstantTerm(1) + sum(Term.(var_symbol.(regrNameV))); 
    fmla = term(var_label(lhsVar)) ~ rhs;

    mdl = lm(fmla, dfRegr; contrasts = cDict);
    return mdl, idxV
end

function make_contrasts_dict(regrNameV)
    cDict = Dict{Symbol, Any}();
    for vName in [:age, :gender, :gradDegree, :jobRelatedToDegree, GradOccs, RequireBA]
        if vName in regrNameV
            cDict[var_symbol(vName)] = DummyCoding();
        end
    end
    return cDict;
end

function find_rows_to_keep(dfRegr, regrNameV, lhsVar)
    keepV = trues(nrow(dfRegr));

    for vName in vcat(regrNameV, lhsVar)
        for (iRow, x) in enumerate(dfRegr[!, var_label(vName)])
            keepV[iRow] = keepV[iRow] && keep_value(x);
        end
    end
    idxV = findall(keepV);
    return idxV;
end

keep_value(x :: Number) = !(isnan(x)  ||  isinf(x));
keep_value(x :: Missing) = false;
keep_value(x) = true;

function check_regressors(dfRegr, regrNameV)
    isValid = true;
    for regrName in regrNameV
        varValid, msg = check_regressor(dfRegr, regrName);
        if !varValid
            isValid = false;
            @warn "Invalid regressor: $(regrName)  $msg";
        end
    end
    return isValid;
end

function check_regressor(dfRegr, regrName)
    vNname = var_label(regrName);
    if !(vNname in names(dfRegr))
        return false, "Not found: $vNname";
    end
       
    v = dfRegr[!, vNname];
    if any(ismissing.(v))
        return false, "Missing values";
    elseif (eltype(v) <: Number)  &&  (any(isnan.(v)) || any(isinf.(v)))
        return false, "Invalid numbers";
    end

    return true, "";
end



## --------  Grouped statistics

function nscg_ue_stats(df, ds; io = stdout)
    gradOccVars = [GradOccs, RequireBA];
    varNamesV = (
        [LogEarnings, LogWeeklyWage, LogEarnResidual, LogWageResidual],
        [gradOccVars...,:gradDegree, :jobRelatedToDegree],
        job_satisfaction_vars()
    );
    for gradOccVar in gradOccVars
        for varNameV in varNamesV
            dfOut = nscg_stats_grouped(df, gradOccVar, varNameV, ds);
            println(io, "\n", dfOut, "\n");
        end
    end
end

"""
Grouped statistics.
Categorical variables are dropped.
"""
function nscg_stats_grouped(df, grpVars :: MultiGrouping, vNames :: AbstractVector, ds)
    gdf = groupby(df, var_labels(grpVars));
    # Drop variables that are in the grouping variables.
    vSyms = [var_symbol(vn) for vn in vNames if !(vn in grpVars)];
    vSyms = skip_categoricals(df, vSyms);
    vPairs = [[x, :weight] for x in vSyms];

    dfOut = combine(gdf, 
        :weight => sum => :mass,
        vPairs .=> weighted_mean_only .=> vSyms
    );

    dfOut.frac = dfOut.mass ./ sum(dfOut.mass);
    return dfOut;
end

nscg_stats_grouped(df, grpVar :: Grouping, vNames :: AbstractVector, ds) = 
    nscg_stats_grouped(df, [grpVar], vNames, ds);

function skip_categoricals(df, vNames)
    return [vn for vn in vNames if !(df[!, vn] isa CategoricalArray)];
end


# -----------