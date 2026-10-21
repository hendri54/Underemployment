@testitem "UE by requirements" begin
    using DataFrames, Underemployment, Test;
    U = Underemployment;

    # Two occupations, two years. Hand computed solution.
    # Occ A: 30% of jobs require BA. Occ B: 80%.
    df = DataFrame(
        occup = ["A", "A", "A", "B", "B", "A", "A", "B", "B", "B"],
        year = [1, 1, 1, 1, 1, 2, 2, 2, 2, 2],
        fracRequireBA = [0.3, 0.3, 0.3, 0.8, 0.8, 0.3, 0.3, 0.8, 0.8, 0.8],
        BAorMore = [true, true, false, true, false, true, false, false, false, true],
        asecwt = [1.0, 1.0, 2.0, 1.0, 1.0, 2.0, 2.0, 1.0, 1.0, 1.0]
    );
    v = U.UeRequVars;

    dfOccYr = U.occ_year_requirements(df, Years);
    @test nrow(dfOccYr) == 4;
    rowA1 = only(filter(r -> r.occup == "A" && r.year == 1, dfOccYr));
    # mass 4, massBA 2, requBA 1.2, under 0.8
    @test rowA1.mass ≈ 4.0;
    @test rowA1.massBA ≈ 2.0;
    @test rowA1[v.massRequBA] ≈ 1.2;
    @test rowA1[v.massUnder] ≈ 0.8;
    @test rowA1[v.baRatio] ≈ 2.0 / 1.2;
    rowB1 = only(filter(r -> r.occup == "B" && r.year == 1, dfOccYr));
    # mass 2, massBA 1, requBA 1.6: assumption fails; clamped to 0
    @test rowB1[v.massUnderUnclamped] ≈ -0.6;
    @test rowB1[v.massUnder] ≈ 0.0;
    @test rowB1[v.baRatio] < 1.0;

    dfY = U.ue_by_requirements(dfOccYr, Years);
    @test dfY.year == [1, 2];
    # Year 1: massBA = 3; under = 0.8 (clamped), 0.2 (unclamped)
    @test dfY[1, v.fracUnderRequ] ≈ 0.8 / 3.0;
    @test dfY[1, v.fracUnderRequUnclamped] ≈ 0.2 / 3.0;
    # Short occs: B holds 1 of 3 BA workers
    @test dfY[1, v.fracBAinShortOccs] ≈ 1.0 / 3.0;
    # Year 2: A: mass 4, BA 2, requ 1.2 -> 0.8. B: mass 3, BA 1, requ 2.4 -> -1.4 (clamped 0)
    @test dfY[2, v.fracUnderRequ] ≈ 0.8 / 3.0;
    @test dfY[2, v.fracUnderRequUnclamped] ≈ (0.8 - 1.4) / 3.0;
end
