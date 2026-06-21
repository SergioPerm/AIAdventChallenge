import Foundation

enum TaskStage: String, Codable, CaseIterable, Identifiable {
	case planning
	case execution
	case validation
	case done

	var id: String { rawValue }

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
				return "Execute the current step"
			case .validation:
				return "Validate the result"
			case .done:
				return "Task is complete"
		}
	}

	var defaultExpectedAction: String {
		switch self {
			case .planning:
				return "Create a concise plan and wait for the next instruction."
			case .execution:
				return "Continue execution using the saved task request and current step."
			case .validation:
				return "Check the result and describe any remaining issues."
			case .done:
				return "Do not continue this task unless the user starts or resumes a task."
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

		return """
		[Task state]
		Original request: \(userRequest)
		Stage: \(stage.rawValue)
		Current step: \(currentStep)
		Expected action: \(expectedAction)
		Paused: \(isPaused ? "yes" : "no")
		Completed: \(isCompleted ? "yes" : "no")\(notesBlock)
		"""
	}
}
