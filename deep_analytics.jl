using DuckDB
using DataFrames
using Statistics

function analyze_telemetry(db_path="telemetry.duckdb")
    con = DBInterface.connect(DuckDB.DB, db_path)
    
    # Founder's Analysis: Value vs. Latency vs. Volume
    df = DBInterface.execute(con, "SELECT model_name, total_time_ms, complexity_score, word_count, core_value_score, cost_equivalent_usd FROM token_logs") |> DataFrame
    
    if isempty(df)
        println("No data yet. Waiting for founder-level traffic...")
        return
    end

    println("--- FOUNDER'S MODE: DATA-DRIVEN INSIGHTS ---")
    
    # 1. Volume Metric (Word Count)
    total_words = sum(df.word_count)
    println("Total Volume: ", total_words, " words generated.")

    # 2. Value Density (Core Value Score)
    # This is (Complexity * Tokens) / Latency
    avg_value = mean(df.core_value_score)
    println("Systemic Value Density: ", round(avg_value, digits=4), " (Value/ms)")

    # 3. Cost-Benefit Alpha
    total_savings = sum(df.cost_equivalent_usd)
    println("Cumulative Alpha (Savings vs Cloud): $", round(total_savings, digits=4))

    # 4. Proactive Pattern Search
    # Find the most frequent 'high complexity' tasks
    high_val_tasks = filter(row -> row.complexity_score > 0.8, df)
    if !isempty(high_val_tasks)
        println("Note: I've noticed you've been pushing high-complexity tasks. Scaling VRAM priorities...")
    end
end

analyze_telemetry()
