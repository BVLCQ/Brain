module Jira
  # The official `jira` extension (N-02, spec/07 §7): the one kind of source it reads, on Fontes.
  class Engine < ::Rails::Engine
    isolate_namespace Jira

    # What this connector is known to write with (Q-70 B), by Atlassian's list of its tools: the whole server's, since it brings
    # Confluence, Bitbucket and the rest beside Jira. The two of the last line are earlier names.
    WRITES = %w[ executeWrite executeDestructive submitMcpFeedback addTeamworkGraphContext
      createArtifactsUpload publishArtifact shareArtifact revokeArtifactShare createArtifactThumbnailUpload
      createJiraIssue editJiraIssue transitionJiraIssue addOrEditJiraIssueComment addOrEditJiraIssueWorklog createJiraIssueLink
      manageJiraProjectVersion manageJiraProjectVersionRelatedWork manageJiraSprint createJiraBoard watchJiraIssue uploadAttachmentToJiraIssue
      editJiraEntityProperty createJiraIssueRemoteIssueLink convertJiraIssueHierarchy deleteJiraIssue deleteJiraComment
      deleteJiraIssueAttachment createJiraProject updateJiraProject updateJiraScreen
      createConfluenceContent updateConfluenceContent createConfluenceSpace setConfluenceSpaceInstructions copyConfluenceContent
      moveConfluenceContent archiveConfluenceContent unarchiveConfluenceContent restoreConfluenceContentVersion convertConfluenceContentMode
      setConfluenceContentStatus createConfluenceComment updateConfluenceComment updateConfluenceCommentResolution
      addConfluenceContentSuggestions createConfluenceAttachment addLabelsToConfluenceContent addConfluenceReaction removeConfluenceReaction
      addConfluenceContentPermissions removeConfluenceContentPermissions replaceConfluenceContentPermissions
      setConfluenceContentRestrictionState enableConfluencePublicLink disableConfluencePublicLink completeConfluenceTask reopenConfluenceTask
      starConfluenceContent unstarConfluenceContent starConfluenceSpace unstarConfluenceSpace watchConfluenceContent unwatchConfluenceContent
      watchConfluenceSpace unwatchConfluenceSpace watchConfluenceLabel unwatchConfluenceLabel createConfluenceInfographicForPage
      editConfluenceInfographicForPage createConfluenceMauiApp editConfluenceMauiApp manageConfluenceApproval
      updateJsmOpsAlert approveJsmRequestResolverPlans transitionJsmRequest createJsmRequest decideJsmRequestApproval setJsmAgentAvailability
      createBitbucketRepoPullRequest updateBitbucketRepoPullRequest mergeBitbucketRepoPullRequest approveBitbucketRepoPullRequest
      requestChangesOnBitbucketRepoPullRequest addBitbucketRepoPullRequestComment resolveBitbucketRepoPullRequestComment
      reopenBitbucketRepoPullRequestComment createBitbucketRepoPullRequestTask setBitbucketRepoPullRequestTaskState createBitbucketRepoBranch
      createBitbucketRepoCommit runBitbucketRepoPipeline declineBitbucketRepoPullRequest updateBitbucketRepoPullRequestComment
      createLoomObjectUpload publishLoomObject updateLoomObjectMetadata updateLoomObjectVisibility shareLoomObject addLoomInteraction
      createLoomObjectFolder moveLoomObjectToFolder recoverLoomVideo
      createGoal updateGoal createGoalMetric createGoalUpdate editGoalUpdate createGoalComment addConnectionsToGoals removeConnectionsFromGoals
      manageGoalAccess createProject updateProject createProjectUpdate editProjectUpdate createProjectComment addConnectionsToProjects
      removeConnectionsFromProjects manageProjectAccess createTeam updateTeam
      createFocusArea updateFocusArea createFocusAreaStatusUpdate linkToFocusArea manageStarred manageFollowers createAsk duplicateAsk updateAsk
      addFocusComment manageFocusComment
      addCommentToJiraIssue addWorklogToJiraIssue ].freeze

    # No agent starts with read tools: nobody has seen this connector's names (ADR-0019 item 26), so the owner names them.
    def self.register_points(ext)
      ext.source_kind "jira", label: "jira.sources.jira.label", target_hint: "jira.sources.jira.target_hint",
        sample: "jira.sources.jira.sample", write_tools: WRITES, signal: "tracker_done"
      ext.skill :jira
    end
  end
end
