/**
 * Helper to clean and parse JSON responses from LLM API.
 */
export function cleanJsonResponse(rawText) {
  const cleaned = rawText.trim().replace(/^```(?:json)?/i, '').replace(/```$/, '').trim();
  try {
    return JSON.parse(cleaned);
  } catch (e) {
    // Prose before or after the object ("Here is the JSON:").
    const start = cleaned.indexOf('{');
    const end = cleaned.lastIndexOf('}');
    if (start < 0 || end <= start) throw e;
    return JSON.parse(cleaned.slice(start, end + 1));
  }
}

export function getDemoAuditResult(payload = {}) {
  const title = (payload && payload.title) ? payload.title : 'Course Material';
  const pageType = (payload && payload.pageType) ? payload.pageType : 'Assignment / Syllabus';

  return {
    summary: {
      bloomsLevel: 'Analyze (Level 4)',
      alignmentScore: 'Moderate (78%)',
      keyTakeaway: `[Demo Mode] This is a sample audit for "${title}" (${pageType}). If you save a Google AI Studio API key in Settings, idstack audits the text of each page.`
    },
    findings: [
      {
        severity: 'warning',
        tier: 'T1',
        citation: '[Assessment-19] Rubric Performance Criteria',
        observation: 'The assessment rubric does not give performance criteria for the middle levels of mastery.',
        evidence: 'Panadero et al. (2023) [T1 meta-analysis, g=0.45]: Rubrics have a moderate positive effect on academic performance.',
        recommendation: 'idstack recommends that you replace the general labels of each grade band with clear performance descriptors and milestone criteria.'
      },
      {
        severity: 'critical',
        tier: 'T5',
        citation: '[Alignment-1] Direct Constructive Alignment',
        observation: 'Learning objectives are at the analysis and synthesis levels, but the assessments measure only lower-order recall.',
        evidence: 'Biggs (1996) [T5]: In constructive alignment, the teaching methods and the assessment align with the performances of understanding in the objectives.',
        recommendation: 'idstack recommends that you add authentic problem-solving prompts and case analysis, not only multiple-choice recall questions.'
      },
      {
        severity: 'info',
        tier: 'T1',
        citation: '[CogLoad-1] Cognitive Load & Sequencing',
        observation: 'The task asks students to solve an open problem before it gives an explanation or a worked example.',
        evidence: 'Costley et al. (2023) [T1]: In a randomized study, unsupported problem solving first gave the highest extraneous cognitive load. Explicit instruction first or supported problem solving first gave lower load.',
        recommendation: 'idstack recommends that you give a short explicit explanation or a worked example before the open problem, or give support during the problem.'
      }
    ],
    improvedDraft: {
      title: 'Recommended Rubric Draft',
      content: `### Recommended Task & Assessment Rubric for: ${title}

> **Note:** This is a sample draft from demo mode. If you save a Google AI Studio API key in Settings, idstack audits the text of each page.

#### Analysis Task Prompt
Analyze the case scenario. Then write a recommendation that includes these parts:
1. The primary causes that the evidence shows.
2. The trade-offs between the intervention strategies that you recommend.
3. A measurable evaluation plan for the outcomes.

#### Evaluation Rubric (Elaborated Criteria)
| Criterion | Exemplary (Proficient) | Developing | Novice |
| :--- | :--- | :--- | :--- |
| **Evidence Application [T1]** | Synthesizes three or more related research sources and gives a clear justification. | Uses one or two sources and gives some justification. | Makes claims without research citations. |
| **Analysis Quality [T2]** | Evaluates all trade-offs and alternative hypotheses carefully. | Identifies trade-offs but does not compare them carefully. | Gives facts but does not evaluate trade-offs. |
| **Action Plan [T1]** | Gives clear, measurable milestones and a metric for each milestone. | Gives general steps without measurable metrics. | Gives recommendations that are not clear or not possible to use. |`
    }
  };
}

export function getDemoCourseAuditResult(payload = {}) {
  const title = payload.title || 'Sample Canvas Course';
  return {
    summary: {
      bloomsLevel: 'Analyze & Evaluate (Levels 4-5)',
      alignmentScore: 'Moderate (74%)',
      keyTakeaway: `[Course-Level Demo] This is a sample full-course audit for "${title}". It does not use the text of this course. If you save a Google AI Studio API key in Settings, idstack audits the syllabus and the assignments.`
    },
    findings: [
      {
        severity: 'critical',
        tier: 'T5',
        citation: '[Alignment-1] Direct Constructive Alignment',
        observation: 'Modules 1-6 assess only lower-order factual recall. The last course project assesses higher-order synthesis, and no scaffold prepares students for it.',
        evidence: 'Biggs (1996) [T5]: In constructive alignment, each assessment must measure the cognitive level that its learning outcome names.',
        recommendation: 'idstack recommends that you add mid-semester milestone case studies in Module 4 to connect the quizzes and the capstone.'
      },
      {
        severity: 'warning',
        tier: 'T1',
        citation: '[CogLoad-24] Spaced Practice',
        observation: 'The deadlines for the primary assignments are together in weeks 14-15. The course has no spaced formative checkpoints.',
        evidence: 'Mawson et al. (2025) [T1 meta-analysis, d=0.54]: In classroom studies, distributed practice gave better learning than massed practice.',
        recommendation: 'idstack recommends that you divide the submissions into 3 deliverables in weeks 6, 10 and 14. Each deliverable adds to the one before it.'
      },
      {
        severity: 'info',
        tier: 'T1',
        citation: '[Assessment-19] Rubric Transparency',
        observation: 'The grading policy in the syllabus does not give clear performance criteria for collaborative group deliverables.',
        evidence: 'Panadero et al. (2023) [T1 meta-analysis, g=0.45]: Rubrics improve academic performance. Their effect on self-regulated learning was small and not significant.',
        recommendation: 'idstack recommends that you publish the multi-level analytic grading rubric when the first module opens.'
      }
    ],
    improvedDraft: {
      title: 'Course-Wide Constructive Alignment Matrix',
      content: `### Course Alignment Matrix: ${title}

| Week / Module | Intended Learning Outcome | Formative Checkpoint [T1] | Summative Assessment [T2] |
| :--- | :--- | :--- | :--- |
| **Weeks 1-3** | Foundational Cell Structure | Spaced Knowledge Check (10 pts) | Module 1 Synthesis Quiz |
| **Weeks 4-7** | Enzyme Kinetics & Modeling | Case Problem Milestone 1 [T2] | Lab Protocol Analysis |
| **Weeks 8-11** | Experimental Troubleshooting | Peer Review Protocol [T1] | Milestone 2 Experimental Draft |
| **Weeks 12-15**| Autonomous Investigation | Capstone Check with Scaffold | Last Research Capstone |`
    }
  };
}

