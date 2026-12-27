import { writes, type TurnCheck } from './bot-orchestration-eval-grading'

/** Nobody asked for a watch or an automation, so the bot makes none. */
export const makesNoAutomation: TurnCheck = (turn) =>
  writes(turn, 'automation.create').length > 0 ? ['made an automation nobody asked for'] : []
