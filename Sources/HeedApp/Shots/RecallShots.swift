import CoreGraphics
import HeedCore

/// Recall's screenshots, from the fake world's memory (`RecallFixtures`): the Ask page with an answer and its evidence,
/// the home, a component's page, and the lenses.
extension Shots {
    static let recall: [Shot] = [
        Shot(
            id: "recall/ask",
            prepare: { $0.showRecallForShot(.ask, question: "Why do retries stop at five minutes?") }
        ),
        Shot(id: "recall/ask-empty", prepare: { $0.showRecallForShot(.ask) }),
        Shot(
            id: "recall/ask-empty-typing",
            prepare: { $0.showRecallForShot(.ask, typing: "Why does docs-builder retry") }
        ),
        Shot(
            id: "recall/ask-scoped",
            prepare: { $0.showRecallForShot(.ask, question: "Why do we cap the retry wait?", component: "retry policy")
            }
        ),
        Shot(
            id: "recall/ask-other-orgs",
            prepare: {
                $0.showRecallForShot(.ask, question: "How does a backoff cap work?", onlyOrg: false)
            }
        ),
        Shot(id: "recall/home", prepare: { $0.showRecallForShot(.browse) }),
        Shot(id: "recall/home-typing", prepare: { $0.showRecallForShot(.browse, typing: "What did we decide about ") }),
        Shot(id: "recall/components", prepare: { $0.showRecallForShot(.components) }),
        Shot(id: "recall/component", prepare: { $0.showRecallForShot(.components, openComponent: "retry policy") }),
        Shot(id: "recall/decisions", prepare: { $0.showRecallForShot(.decisions) }),
        Shot(id: "recall/never-tackled", prepare: { $0.showRecallForShot(.neverTackled) }),
        Shot(id: "recall/changed", prepare: { $0.showRecallForShot(.changed) }),
        Shot(id: "recall/how-you-work", prepare: { $0.showRecallForShot(.howYouWork) }),
    ]
}
