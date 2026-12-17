import '../../../client/app_client/domain/faces_models.dart';
import 'member_avatar.dart';

/// What gives a chat the portrait of the agent who speaks ([AgUiChatDiscussion.resolveMemberAvatar]), from the faces of its
/// team ([EntitiesApi.fetchFaces]): found by the member's id, else by its name. An agent without a portrait gets what
/// [fallback] gives, else its initials.
AgUiMemberAvatar? Function(AgUiChatMember member) faceAvatarResolver(AgentivityFaces? faces, {AgUiMemberAvatar? Function(AgUiChatMember member)? fallback}) =>
    (member) {
      final face = faces?.find(agentId: member.memberEntityId, name: member.displayName);
      if (face?.portraitUrl case final url?) return AgUiMemberAvatar(imageUrl: url);
      return fallback?.call(member);
    };
