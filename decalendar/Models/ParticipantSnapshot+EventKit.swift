import EventKit

extension ParticipantSnapshot {
    /// EventKit の参加者から、値だけを写し取る。
    init(_ participant: EKParticipant) {
        self.init(
            name: participant.name,
            url: participant.url.absoluteString,
            status: ParticipantStatus(participant.participantStatus),
            kind: ParticipantKind(participant.participantType),
            isCurrentUser: participant.isCurrentUser
        )
    }
}

extension ParticipantStatus {
    init(_ status: EKParticipantStatus) {
        switch status {
        case .unknown: self = .unknown
        case .pending: self = .pending
        case .accepted: self = .accepted
        case .declined: self = .declined
        case .tentative: self = .tentative
        case .delegated: self = .delegated
        case .completed: self = .completed
        case .inProcess: self = .inProcess
        @unknown default: self = .unknown
        }
    }
}

extension ParticipantKind {
    init(_ type: EKParticipantType) {
        switch type {
        case .unknown: self = .unknown
        case .person: self = .person
        case .room: self = .room
        case .resource: self = .resource
        case .group: self = .group
        @unknown default: self = .unknown
        }
    }
}
