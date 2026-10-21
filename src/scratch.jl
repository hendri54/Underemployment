function run_all()
    params = load_params();
    u = eqn8_u(params);
    m1 = eqn8_m1(u, fbar2, phi, params);
    m2 = eqn8_m2(u, fbar1, phi, params);
end

# These would be computed by interpolation from the loaded grids Fbar_i(W)
fbar1(W) = W .^ 0.5;
fbar2(W) = W .^ 0.7;
phi(W) = 1 ./ (1 .+ exp(-W));

"""
Stub that stands in for loading parameters.
"""
function load_params()
    params = (
        lambda0 = [0.1, 0.2],
        m = [1.0, 2.0],
        W1grid = collect(LinRange(2.0, 5.0, 10)),
        W2grid = collect(LinRange(3.0, 7.0, 10)),
        W1upper = 10.0,
        W2upper = 10.0
    );
    return params;
end

function eqn6_Gi(W, Fi, Phi, di, mi, u, i, params)
    rhs = (params.lambda0[i] .* Fi.(W) - Phi.(W)) ./ di.(W) .* u;
    Gi = rhs ./ mi;
    return Gi;
end

function eqn7_di(W, Fbar1, Fbar2, i, params)
    return params.lambda0[i] .+ params.lambda1[i] .* Fbar1.(W) .+ params.lambda2[i] .* Fbar2.(W);
end

function eqn8_u(params)
    return 1 - params.m[1] - params.m[2];
end

function eqn8_m1(u, fbar2, phi, params)
    numer = params.lambda0[1] - phi(params.W1upper);
    denom = params.lambda10 + params.lambda1[2] * fbar2(params.W1upper);
    return u .* numer ./ denom;
end


# ------------