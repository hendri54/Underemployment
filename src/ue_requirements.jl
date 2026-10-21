## ----------  Underemployment based on BLS education requirements

"""
Alternative underemployment (UE) series based on BLS/ORS education requirements.

Logic for occupation `j` in year `t`:
- A fraction `fracRequireBA(j)` of jobs requires a BA (ORS data; constant over time).
- Assume there is no overemployment: all of these jobs are held by BA workers.
- Then `massRequBA(j,t) = fracRequireBA(j) * mass(j,t)` BA workers are well matched.
- The remaining BA workers are underemployed: `massUnder(j,t) = massBA(j,t) - massRequBA(j,t)`.

If `massBA < massRequBA`, there are fewer BA workers than jobs that require a BA. Then the "no overemployment" assumption fails. These (j,t) cells are reported separately. In the main series, their UE count is set to 0 (clamped). An unclamped series is also computed.

The UE rate in year `t` is the mass underemployed divided by the mass of BA workers in `t`.

Main variables (names in `UeRequVars`):
- `baRatio = massBA / massRequBA`: ratio of BA workers to jobs requiring a BA. Below 1 means the assumption fails.
"""
function show_ue_by_requirements(dfCps, ds; yearVar = Years)
    dfOccYr = occ_year_requirements(dfCps, yearVar);
    dfY = ue_by_requirements(dfOccYr, yearVar);
    add_cutoff_based_ue!(dfY, dfCps, ds, yearVar);

    fPath = plot_ue_by_requirements(dfY, yearVar, ds);
    report_short_occs(dfCps, ds);
    return fPath
end

# Variable names for the requirements based UE series.
const UeRequVars = (
    massRequBA = :massRequBA,
    massUnder = :massUnder,
    massUnderUnclamped = :massUnderUnclamped,
    baRatio = :baRatio,
    fracUnderRequ = :fracUnderRequ,
    fracUnderRequUnclamped = :fracUnderRequUnclamped,
    # Share of BA workers in (occ, year) cells with baRatio < 1
    fracBAinShortOccs = :fracBAinShortOccs,
    );


"""
Mass, mass of BAs, and BA requirements by (occupation, year).
Rows with missing `fracRequireBA` are dropped.
"""
function occ_year_requirements(dfCps, yearVar)
    vOcc = var_label(Occupations);
    vYr = var_label(yearVar);
    vReq = var_label(FracRequireBA);
    df = dropmissing(select(dfCps, vOcc, vYr, vReq, "BAorMore", WeightVar));

    gdf = groupby(df, [vOcc, vYr]);
    dfOut = @combine gdf begin
        :mass = sum($WeightVar);
        :massBA = sum($WeightVar .* :BAorMore);
        $vReq = first($vReq);
    end
    add_ue_mass!(dfOut);
    return dfOut
end

"""
Add the BA requirement mass and the underemployed mass to a DataFrame with 
columns `mass`, `massBA`, and `fracRequireBA`.
"""
function add_ue_mass!(df)
    v = UeRequVars;
    df[!, v.massRequBA] = df[!, var_label(FracRequireBA)] .* df.mass;
    df[!, v.massUnderUnclamped] = df.massBA .- df[!, v.massRequBA];
    df[!, v.massUnder] = max.(df[!, v.massUnderUnclamped], 0.0);
    df[!, v.baRatio] = ba_ratio.(df.massBA, df[!, v.massRequBA]);
    return nothing
end

"""
Ratio of BA workers to jobs requiring a BA. `Inf` if no job requires a BA.
"""
function ba_ratio(massBA, massRequBA)
    if massRequBA > 0
        return massBA / massRequBA;
    else
        return Inf;
    end
end


"""
Aggregate (occupation, year) cells into the UE series by year.
"""
function ue_by_requirements(dfOccYr, yearVar)
    v = UeRequVars;
    gdf = groupby(dfOccYr, var_label(yearVar));
    dfY = @combine gdf begin
        :mass = sum(:mass);
        :massBA = sum(:massBA);
        $(v.massRequBA) = sum($(v.massRequBA));
        $(v.massUnder) = sum($(v.massUnder));
        $(v.massUnderUnclamped) = sum($(v.massUnderUnclamped));
        $(v.fracBAinShortOccs) = 
            sum(:massBA .* ($(v.baRatio) .< 1.0)) / sum(:massBA);
    end
    dfY[!, v.fracUnderRequ] = dfY[!, v.massUnder] ./ dfY.massBA;
    dfY[!, v.fracUnderRequUnclamped] = dfY[!, v.massUnderUnclamped] ./ dfY.massBA;
    sort!(dfY, var_label(yearVar));
    return dfY
end


"""
Add the existing cutoff-based UE rate (`fracUnder`) for comparison.
"""
function add_cutoff_based_ue!(dfY, dfCps, ds, yearVar)
    dfCut = stats_grouped(dfCps, yearVar, ds);
    select!(dfCut, var_label(yearVar), var_label(FracUnder));
    leftjoin!(dfY, dfCut; on = var_label(yearVar));
    return nothing
end


function plot_ue_by_requirements(dfY, yearVar, ds)
    v = UeRequVars;
    # No lower y limit: the unclamped series can be negative.
    axisOpts = default_axis_opts();
    fig = multi_line_graph(dfY, yearVar, fig_label(yearVar),
        [v.fracUnderRequ, v.fracUnderRequUnclamped, var_symbol(FracUnder)],
        ["Requirements based", "Requirements based, unclamped", 
            "Cutoff based ($(fracRequBa_cutoff(ds)))"];
        axisOpts);

    fPath = fig_path("fracUnderRequ", yearVar, ds);
    figsave(fPath, fig; figData = dfY, figNotes = [
        "Fraction of BA workers who are underemployed.",
        "Requirements based: in each (occupation, year), fracRequireBA * mass workers hold jobs requiring a BA. Assuming no overemployment, the remaining BA workers are underemployed.",
        "Clamped: cells with fewer BA workers than jobs requiring a BA contribute 0. Unclamped: they contribute negative values.",
        "Cutoff based: BA workers in occupations with fracRequireBA below the cutoff (existing definition).",
        "fracBAinShortOccs: share of BA workers in cells with fewer BA workers than jobs requiring a BA."
    ]);
    return fPath
end


"""
Report occupations where the "no overemployment" assumption fails:
fewer BA workers than jobs requiring a BA (`baRatio < 1`).
By year group, sorted by the mass of BA workers.
"""
function report_short_occs(dfCps, ds; yearVar = YearGroups)
    v = UeRequVars;
    dfOccYr = occ_year_requirements(dfCps, yearVar);
    add_ba_shares!(dfOccYr, yearVar);
    dfShort = @subset(dfOccYr, $(v.baRatio) .< 1.0);
    sort!(dfShort, [var_label(yearVar), :massBA]; rev = true);
    select!(dfShort, var_label(yearVar), var_label(Occupations), 
        var_label(FracRequireBA), var_label(FracBA), :shareOfBAs, v.baRatio);

    fPath = out_path("fracUnderRequ_shortOccs", yearVar, TextFile, ds);
    open(fPath, "w") do io
        println(io, "Occupations with fewer BA workers than jobs requiring a BA (baRatio < 1).");
        println(io, "shareOfBAs: share of all BA workers in the year group.\n");
        show(io, dfShort; allrows = true, allcols = true);
    end
    return fPath
end

"""
Add fraction BA in each cell and each cell's share of all BA workers in the year.
"""
function add_ba_shares!(dfOccYr, yearVar)
    dfOccYr[!, var_label(FracBA)] = dfOccYr.massBA ./ dfOccYr.mass;
    gdf = groupby(dfOccYr, var_label(yearVar));
    dfYr = @combine gdf begin
        :massBAyear = sum(:massBA);
    end
    leftjoin!(dfOccYr, dfYr; on = var_label(yearVar));
    dfOccYr.shareOfBAs = dfOccYr.massBA ./ dfOccYr.massBAyear;
    select!(dfOccYr, Not(:massBAyear));
    return nothing
end

# ---------------
