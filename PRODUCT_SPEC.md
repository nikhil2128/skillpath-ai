# SkillPath AI — Product Requirements

## 1. Product Overview

SkillPath AI is a platform that helps software developers understand their current technical capabilities, identify skill gaps, and build personalized learning roadmaps based on their career goals, projects, or target technology stacks.

## 2. Core Features

### 2.1 Skill Profile

Users should be able to:

- Create and manage their technical skill profile.
- Add, edit, and remove skills.
- Assign proficiency levels.
- Record experience and relevant details.
- Define learning goals.

Proficiency levels:

| Level | Description |
|---|---|
| 0 | Not familiar |
| 1 | Beginner |
| 2 | Intermediate |
| 3 | Advanced |
| 4 | Expert |

### 2.2 Goal Management

Users should be able to define a target such as:

- A technical job role.
- A software project.
- A programming language or technology stack.
- A specific technical specialization.

Each goal should have associated skill requirements and proficiency expectations.

### 2.3 Skill Gap Analysis

Compare the user's current skills against the requirements of their selected goal.

The system should:

- Identify missing skills.
- Identify skills with insufficient proficiency.
- Calculate the proficiency gap.
- Explain why each skill is required.
- Consider prerequisite dependencies.
- Allow users to add or remove additional required skills.

Use the existing skills.json as the initial source of skill taxonomy and dependency information.

The gap analysis must be deterministic and independently testable.

### 2.4 Personalized Learning Roadmap

Generate an ordered learning path based on identified gaps.

Each learning step should include:

- Skill name.
- Description.
- Reason for learning the skill.
- Prerequisites.
- Recommended resources.
- Estimated learning effort.
- Completion status.

The roadmap must respect prerequisite dependencies.

### 2.5 Progress Tracking

Users should be able to:

- Mark learning steps as completed.
- View completed and pending skills.
- See overall roadmap progress.
- Identify their next recommended learning step.
- Recalculate their roadmap when goals or skill profiles change.

Preserve completed progress where the corresponding learning steps remain relevant.

### 2.6 AI Learning Assistant

Provide a context-aware assistant that can:

- Explain skill gaps.
- Explain why a particular skill matters.
- Recommend the next skill to learn.
- Personalize learning recommendations.
- Suggest alternative learning approaches.
- Answer questions about the user's learning roadmap.

The AI assistant should use the user's relevant profile, goals, and learning history.

The deterministic skill analysis engine remains authoritative. AI must not invent skill dependencies or override proficiency calculations.

Implement graceful fallback recommendations when the AI provider is unavailable.

## 3. Main Application Screens

1. Dashboard
2. My Skills
3. Goals
4. Skill Gap Analysis
5. Learning Roadmap
6. Progress Tracking
7. AI Learning Assistant

## 4. User Experience Requirements

- Professional SaaS dashboard.
- Responsive layout.
- Intuitive navigation.
- Clear progress visualization.
- Accessible and consistent UI components.
- Meaningful empty states.
- Loading and error states.
- Clear feedback after user actions.

## 5. Non-Functional Requirements

- Secure authentication and authorization.
- User data isolation.
- Reliable data persistence.
- Scalable application architecture.
- Efficient database queries.
- Graceful external service failure handling.
- Automated tests for core business logic.
- Maintainable and well-documented code.

## 6. Scope Management

Implement features incrementally.

The detailed technical design, database schema, and implementation sequence should be established after inspecting the existing repository and skills.json.