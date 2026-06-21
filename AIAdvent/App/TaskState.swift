import Foundation

enum TaskStage: String, Codable, CaseIterable, Identifiable {
	case planning
	case execution
	case validation
	case done

	var id: String { rawValue }

	var allowedNextStages: [TaskStage] {
		switch self {
			case .planning:
				return [.execution]
			case .execution:
				return [.validation]
			case .validation:
				return [.execution, .done]
			case .done:
				return []
		}
	}

	var defaultNextStage: TaskStage? {
		switch self {
			case .planning:
				return .execution
			case .execution:
				return .validation
			case .validation:
				return .done
			case .done:
				return nil
		}
	}

	func canTransition(to targetStage: TaskStage) -> Bool {
		allowedNextStages.contains(targetStage)
	}

	var title: String {
		switch self {
			case .planning:
				return "Planning"
			case .execution:
				return "Execution"
			case .validation:
				return "Validation"
			case .done:
				return "Done"
		}
	}

	var defaultCurrentStep: String {
		switch self {
			case .planning:
				return "Prepare a plan"
			case .execution:
				return "Execute the approved plan"
			case .validation:
				return "Validate the result"
			case .done:
				return "Summarize the completed task"
		}
	}

	var defaultExpectedAction: String {
		switch self {
			case .planning:
				return "Create a concise plan only. Do not implement yet. Wait for the next lifecycle transition."
			case .execution:
				return "Execute the approved or previously produced plan. If the saved plan is missing, execute the original task request with the available context instead of asking for the plan again."
			case .validation:
				return "Validate the executed result. Do not add new implementation unless validation finds issues and the task transitions back to execution."
			case .done:
				return "Provide a concise final summary and do not continue further work unless the user starts a new task."
		}
	}
}

struct TaskState: Codable, Equatable, Identifiable {
	let id: String
	var userRequest: String
	var stage: TaskStage
	var currentStep: String
	var expectedAction: String
	var notes: String
	var isPaused: Bool
	var isCompleted: Bool
	let createdAt: Date
	var updatedAt: Date

	init(
		id: String = UUID().uuidString,
		userRequest: String,
		stage: TaskStage = .planning,
		currentStep: String = TaskStage.planning.defaultCurrentStep,
		expectedAction: String = TaskStage.planning.defaultExpectedAction,
		notes: String = "",
		isPaused: Bool = false,
		isCompleted: Bool = false,
		createdAt: Date = Date(),
		updatedAt: Date = Date()
	) {
		self.id = id
		self.userRequest = userRequest
		self.stage = stage
		self.currentStep = currentStep
		self.expectedAction = expectedAction
		self.notes = notes
		self.isPaused = isPaused
		self.isCompleted = isCompleted
		self.createdAt = createdAt
		self.updatedAt = updatedAt
	}

	var promptText: String {
		let notesBlock = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			? ""
			: "\nNotes: \(notes)"
		let allowedTransitions = stage.allowedNextStages.isEmpty
			? "none"
			: stage.allowedNextStages.map(\.rawValue).joined(separator: ", ")

		return """
		[Task state]
		Original request: \(userRequest)
		Stage: \(stage.rawValue)
		Current step: \(currentStep)
		Expected action: \(expectedAction)
		Paused: \(isPaused ? "yes" : "no")
		Completed: \(isCompleted ? "yes" : "no")
		Allowed transitions from current stage: \(allowedTransitions)
		Task lifecycle rules: do not work from a later stage until the task state transitions there. If the user asks to skip a required stage, refuse that skip and explain the next allowed transition. Stage outputs in Notes are saved task artifacts; use [Planning output] during Execution and [Execution output] during Validation.\(notesBlock)
		"""
	}
}

enum TaskTransitionError: LocalizedError {
	case paused(stage: TaskStage)
	case completed
	case noAllowedTransition(from: TaskStage)
	case invalid(from: TaskStage, to: TaskStage, allowed: [TaskStage])

	var errorDescription: String? {
		switch self {
			case .paused(let stage):
				return "Task is paused at \(stage.title). Resume it before changing stages."
			case .completed:
				return "Task is already done. Start a new task to continue."
			case .noAllowedTransition(let stage):
				return "No transitions are allowed from \(stage.title)."
			case .invalid(let source, let target, let allowed):
				let allowedText = allowed.isEmpty
					? "none"
					: allowed.map(\.title).joined(separator: ", ")
				return "Transition \(source.title) -> \(target.title) is not allowed. Allowed next stages: \(allowedText)."
		}
	}
}
