import Foundation

/// Loads the bundled curriculum: `Content/tracks.json` plus one JSON file per topic.
final class ContentStore {
    let tracks: [Track]
    let orderedTopics: [Topic]
    let loadErrors: [String]
    /// The bundled interview plan, if there is one.
    let plan: StudyPlan?
    /// Extra problems per topic for the Write drill (`Content/practice.json`); they are
    /// not lesson cards and are not quizzed.
    let practice: [String: [Problem]]

    private let topicsByID: [String: Topic]
    private let questionsByID: [String: Question]
    private let problemsByID: [String: (problem: Problem, topic: Topic)]

    init(tracks: [Track], topics: [Topic], loadErrors: [String] = [], plan: StudyPlan? = nil,
         practice: [String: [Problem]] = [:]) {
        self.plan = plan
        let byID = Dictionary(topics.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // A track only lists topics that actually loaded.
        self.tracks = tracks.map { t in
            Track(id: t.id, title: t.title, subtitle: t.subtitle, symbol: t.symbol,
                  topics: t.topics.filter { byID[$0] != nil })
        }.filter { !$0.topics.isEmpty }
        self.orderedTopics = self.tracks.flatMap { $0.topics.compactMap { byID[$0] } }
        self.topicsByID = byID
        self.loadErrors = loadErrors
        var qs: [String: Question] = [:]
        var ps: [String: (Problem, Topic)] = [:]
        for t in orderedTopics {
            for q in t.questions { qs[q.id] = q }
            for p in t.problems + (practice[t.id] ?? []) { ps[p.id] = (p, t) }
        }
        self.practice = practice.filter { byID[$0.key] != nil }
        questionsByID = qs
        problemsByID = ps
    }

    convenience init(bundle: Bundle = .main) {
        var errors: [String] = []
        let decoder = JSONDecoder()
        var tracks: [Track] = []
        var topics: [Topic] = []
        if let url = bundle.url(forResource: "tracks", withExtension: "json", subdirectory: "Content"),
           let data = try? Data(contentsOf: url),
           let list = try? decoder.decode(TrackList.self, from: data) {
            tracks = list.tracks
        } else {
            errors.append("tracks.json missing or unreadable")
        }
        for id in tracks.flatMap(\.topics) {
            guard let url = bundle.url(forResource: id, withExtension: "json", subdirectory: "Content") else {
                errors.append("\(id): file not bundled")
                continue
            }
            do {
                let topic = try decoder.decode(Topic.self, from: Data(contentsOf: url))
                let good = topic.questions.filter(\.isWellFormed)
                if good.count != topic.questions.count {
                    errors.append("\(id): dropped \(topic.questions.count - good.count) malformed question(s)")
                }
                topics.append(Topic(id: topic.id, title: topic.title, tagline: topic.tagline,
                                    lesson: topic.lesson, problems: topic.problems, questions: good))
            } catch {
                errors.append("\(id): \(error)")
            }
        }
        var plan: StudyPlan?
        if let url = bundle.url(forResource: "plan", withExtension: "json", subdirectory: "Content"),
           let data = try? Data(contentsOf: url) {
            plan = try? decoder.decode(StudyPlan.self, from: data)
            if plan == nil { errors.append("plan.json unreadable") }
        }
        var practice: [String: [Problem]] = [:]
        if let url = bundle.url(forResource: "practice", withExtension: "json", subdirectory: "Content"),
           let data = try? Data(contentsOf: url) {
            if let decoded = try? decoder.decode([String: [Problem]].self, from: data) {
                practice = decoded
            } else {
                errors.append("practice.json unreadable")
            }
        }
        self.init(tracks: tracks, topics: topics, loadErrors: errors, plan: plan, practice: practice)
    }

    var allQuestions: [Question] { orderedTopics.flatMap(\.questions) }
    var allProblems: [(problem: Problem, topic: Topic)] {
        orderedTopics.flatMap { t in t.problems.map { ($0, t) } }
    }

    func topic(_ id: String) -> Topic? { topicsByID[id] }
    func topic(for question: Question) -> Topic? { topicsByID[question.topicID] }
    func question(_ id: String) -> Question? { questionsByID[id] }
    func problem(_ id: String) -> (problem: Problem, topic: Topic)? { problemsByID[id] }

    var problemCount: Int { problemsByID.count }

    /// Every problem, topic by topic in curriculum order: the lesson's own problems, then the
    /// extra practice ones. Topics without problems are left out.
    var problemsByTopic: [(topic: Topic, problems: [Problem])] {
        orderedTopics.compactMap { t in
            let ps = t.problems + (practice[t.id] ?? [])
            return ps.isEmpty ? nil : (t, ps)
        }
    }
    func track(containing topicID: String) -> Track? { tracks.first { $0.topics.contains(topicID) } }
}
