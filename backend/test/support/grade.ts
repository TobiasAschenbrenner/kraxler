import { gradeRankFor, type GradeSystem } from "../../src/modules/routes/grade.js";

export const requiredGradeRank = (system: GradeSystem, value: string): number => {
  const rank = gradeRankFor(system, value);

  if (rank === undefined) {
    throw new Error(`Missing test grade ${system}:${value}.`);
  }

  return rank;
};
