---
name: sequential-thinking
description: A structured reasoning workflow for complex, multi-step problem solving. Use when a task requires deep analysis, systematic decomposition, and iterative validation to ensure correctness and prevent architectural drift.
---

# Sequential Thinking

This skill provides a rigorous framework for decomposing complex requests into manageable, verifiable steps. It emulates a "Chain of Thought" process to maintain clarity and precision throughout the development lifecycle.

## Workflow

### 1. Goal Analysis
- **Explicitly state the primary objective** and all identified constraints.
- **Identify unknowns** and list specific research tasks needed to resolve them.
- **Define "Done"**: What are the empirical success criteria for this task?

### 2. Strategic Decomposition
- **Break the task into logical sub-tasks**. Each sub-task should be independent enough to be validated on its own.
- **Identify dependencies** between sub-tasks.
- **Plan for validation**: Determine how each sub-task will be verified (e.g., specific test cases, lint checks, or manual verification steps).

### 3. Iterative Execution (Plan-Act-Validate)
For each sub-task in the decomposition:
- **Plan**: Briefly describe the specific implementation approach for *this* sub-task.
- **Act**: Perform the necessary tool calls (reads, writes, shell commands).
- **Validate**: Run the planned verification. If validation fails, diagnose the issue and return to the **Plan** phase for this sub-task.

### 4. Continuous Review
- **Assess progress** after each sub-task. Does the current state align with the overall goal?
- **Update the strategy** if new information is discovered during execution.
- **Pivot early**: If an approach is found to be flawed, document the reason and propose an alternative strategy.

## Guidelines for Deep Reasoning
- **Think before acting**: Use the `thought` block to simulate internal reasoning before calling tools.
- **Prioritize empirical evidence**: Never assume a change works without running a test or verification command.
- **Maintain context efficiency**: Only read what is necessary for the current sub-task.
- **Document decisions**: Briefly explain *why* a specific approach was chosen, especially when deviating from common patterns.
