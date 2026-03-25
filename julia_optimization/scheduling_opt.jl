using JuMP
using Gurobi
using Plots
# using Integrals

function scheduling_opt(; optimizer=Gurobi, scenario::Int=1, num_segments::Int=10)
    model = make_scheduling_model(optimizer, scenario, num_segments)
    optimize!(model)
    return model
end

function make_scheduling_model(optimizer=Gurobi, scenario::Int=1, num_segments::Int=10)
    model = Model(optimizer.Optimizer)

    allowed_scenarios = [1, 2, 3]
    if !(scenario in allowed_scenarios)
        error("Invalid scenario: $scenario. Allowed scenarios are: $(allowed_scenarios).")
    end
    
    T = 52 # Weeks of the year
    discount_rate = (1 + 0.1)^(1/52) - 1 # Convert annual discount rate to weekly)

    # Number of wells constructed each week, relaxed to be continuous
    @variable(model, wells_constructed[1:T] >= 0)

    # Scenario 1 or scenario 2: only allowed to build in the first period
    if scenario == 1 || scenario == 2
        for t in 2:T
            @constraint(model, wells_constructed[t] == 0)
        end
    end

    # Total number of wells constructed up to week t
    # Calculate this using a loop to avoid resumming the entire array each time
    @variable(model, total_wells[1:T] >= 0)
    for t in 1:T
        if t == 1
            @constraint(model, total_wells[t] == wells_constructed[t])
        else
            @constraint(model, total_wells[t] == total_wells[t-1] + wells_constructed[t])
        end
    end

    @variable(model, production_seg[t=1:T, s=1:num_segments] >= 0)
    @expression(model, production[t=1:T], sum(production_seg[t, s] for s in 1:num_segments))
    # for t in 1:T
    #     @constraint(model, production[t] == sum(production_seg[t, s] for s in 1:num_segments))
    # end
    # @variable(model, max_production[1:T] >= 0)

    initial_mass = 100.0
    @variable(model, stored_mass[t=1:T] >= 0)
    @constraint(model, stored_mass[1] == initial_mass)
    @constraint(model, [t=2:T], stored_mass[t] == stored_mass[t-1] - production[t-1])

    max_production_possible = max_production_from_mass(initial_mass)
    max_production_values = collect(0:max_production_possible/num_segments:max_production_possible)
    
    seg_max_prod = diff(max_production_values)
    @constraint(model, [t=1:T, s=1:num_segments], production_seg[t, s] <= seg_max_prod[s] * total_wells[t])

    segment_coeffs = average_segment_max_production(max_production_values, num_segments)
    @expression(model, mass_budget_used[t=1:T], sum(segment_coeffs[s] * production_seg[t, s] for s in 1:num_segments))
    for t in 1:T
        @constraint(model, mass_budget_used[t] <= stored_mass[t])
    end
    # if scenario == 1
    #     for t in 1:T
    #         @constraint(model, [s=1:num_segments], sum(segment_coeffs[s] * production_seg[t, s] == stored_mass[t]))
    #     end
    # elseif scenario == 2 || scenario == 3
    #     for t in 1:T
    #         @constraint(model, [s=1:num_segments], sum(segment_coeffs[s] * production_seg[t, s] <= stored_mass[t]))
    #     end
    # end

    @expression(model, capex[t=1:T], wells_constructed[t] * 100.0) # Placeholder capex per well
    @expression(model, opex[t=1:T], production[t] * 1.0) # Placeholder opex per unit of production
    @expression(model, total_cost, sum((capex[t] + opex[t]) / (1 + discount_rate)^(t-1) for t in 1:T))
    @expression(model, revenues, sum(production[t] * 10000.0 for t in 1:T)) # Placeholder revenue per unit of production
    @expression(model, profit, revenues - total_cost)
    @objective(model, Max, profit)
    return model
end

function max_production_from_mass(mass::Float64)
    # Placeholder function to convert mass to production
    # In a real model, this would be based on the physics of the problem
    return mass^2
end

function average_segment_max_production(max_production::Vector{Float64}, num_segments::Int)
    average_prod = Vector{Float64}(undef, num_segments)
    for idx in 1:num_segments
        domain = (max_production[idx], max_production[idx+1])
        average_prod[idx] = 2 / 3 * (domain[2]^(3/2) - domain[1]^(3/2)) / (domain[2] - domain[1])
    end
    return average_prod
end
    
model = scheduling_opt(scenario=3, num_segments=10)

p1 = plot(1:52, value.(model[:production]), xlabel="Week", ylabel="Production", title="Weekly Production", legend=false)
p2 = plot(1:52, value.(model[:stored_mass]), xlabel="Week", ylabel="Stored Mass", title="Stored Mass", legend=false)
p3 = plot(1:52, value.(model[:wells_constructed]), xlabel="Week", ylabel="Total Wells", title="Total Wells", legend=false)
plot(p1, p2, p3, layout=(3, 1), size=(800, 900))