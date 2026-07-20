import Foundation
import GRDB
import PersistentStore

final class TaskStateRepository {
	private let store: PersistentStore

	init(store: PersistentStore) {
		self.store = store
	}

	func fetchLatestTaskState() throws -> TaskState? {
		try store.reader.read { db in
			try TaskStateRecord
				.order(Column("updatedAt").desc, Column("createdAt").desc)
				.fetchOne(db)
				.flatMap(TaskState.init(record:))
		}
	}

	func saveTaskState(_ taskState: TaskState) throws {
		try store.writer.write { db in
			var updatedTaskState = taskState
			updatedTaskState.updatedAt = Date()
			try TaskStateRecord(taskState: updatedTaskState).save(db)
		}
	}

	func deleteAll() throws {
		try store.writer.write { db in
			_ = try TaskStateRecord.deleteAll(db)
		}
	}

	func startTask(request: String) throws -> TaskState {
		let taskState = TaskState(userRequest: request)
		try saveTaskState(taskState)
		return taskState
	}

	func pauseTask(_ taskState: TaskState) throws -> TaskState {
		if taskState.isCompleted {
			throw TaskTransitionError.completed
		}

		var updatedTaskState = taskState
		updatedTaskState.isPaused = true
		updatedTaskState.expectedAction = "Task is paused. Wait for /task resume or the Resume button."
		try saveTaskState(updatedTaskState)
		return updatedTaskState
	}

	func resumeTask(_ taskState: TaskState) throws -> TaskState {
		if taskState.isCompleted {
			throw TaskTransitionError.completed
		}

		var updatedTaskState = taskState
		updatedTaskState.isPaused = false
		updatedTaskState.expectedAction = updatedTaskState.stage.defaultExpectedAction
		try saveTaskState(updatedTaskState)
		return updatedTaskState
	}

	func transitionTask(_ taskState: TaskState, to targetStage: TaskStage) throws -> TaskState {
		if taskState.isPaused {
			throw TaskTransitionError.paused(stage: taskState.stage)
		}

		if taskState.isCompleted {
			throw TaskTransitionError.completed
		}

		let allowedStages = taskState.stage.allowedNextStages
		guard !allowedStages.isEmpty else {
			throw TaskTransitionError.noAllowedTransition(from: taskState.stage)
		}

		guard taskState.stage.canTransition(to: targetStage) else {
			throw TaskTransitionError.invalid(
				from: taskState.stage,
				to: targetStage,
				allowed: allowedStages
			)
		}

		var updatedTaskState = taskState
		updatedTaskState.stage = targetStage
		updatedTaskState.currentStep = targetStage.defaultCurrentStep
		updatedTaskState.expectedAction = targetStage.defaultExpectedAction
		updatedTaskState.isPaused = false
		updatedTaskState.isCompleted = targetStage == .done
		try saveTaskState(updatedTaskState)
		return updatedTaskState
	}
}

private struct TaskStateRecord: Codable, FetchableRecord, PersistableRecord {
	static let databaseTableName = "task_states"

	let id: String
	let userRequest: String
	let stage: String
	let currentStep: String
	let expectedAction: String
	let notes: String
	let isPaused: Bool
	let isCompleted: Bool
	let createdAt: TimeInterval
	let updatedAt: TimeInterval

	init(taskState: TaskState) {
		id = taskState.id
		userRequest = taskState.userRequest
		stage = taskState.stage.rawValue
		currentStep = taskState.currentStep
		expectedAction = taskState.expectedAction
		notes = taskState.notes
		isPaused = taskState.isPaused
		isCompleted = taskState.isCompleted
		createdAt = taskState.createdAt.timeIntervalSince1970
		updatedAt = taskState.updatedAt.timeIntervalSince1970
	}
}

private extension TaskState {
	init?(record: TaskStateRecord) {
		guard let stage = TaskStage(rawValue: record.stage) else {
			return nil
		}

		self.init(
			id: record.id,
			userRequest: record.userRequest,
			stage: stage,
			currentStep: record.currentStep,
			expectedAction: record.expectedAction,
			notes: record.notes,
			isPaused: record.isPaused,
			isCompleted: record.isCompleted,
			createdAt: Date(timeIntervalSince1970: record.createdAt),
			updatedAt: Date(timeIntervalSince1970: record.updatedAt)
		)
	}
}
