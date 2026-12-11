import {
  adminClient,
  corsHeaders,
  jsonResponse,
  requireUser,
  userClientForRequest,
} from "../_shared/midtrans.ts";

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  try {
    const userClient = userClientForRequest(request);
    const adminUser = await requireUser(userClient, request);
    const { data: isAdmin, error: adminError } = await userClient.rpc(
      "is_app_admin",
    );
    if (adminError) throw adminError;
    if (isAdmin !== true) {
      return jsonResponse({ error: "Administrator access required" }, 403);
    }

    const body = await request.json();
    const requestId =
      typeof body.request_id === "string" ? body.request_id.trim() : "";
    if (!requestId) {
      return jsonResponse({ error: "Deletion request ID is required" }, 400);
    }

    const serviceClient = adminClient();
    const { data: deletionRequest, error: requestError } = await serviceClient
      .from("account_deletion_requests")
      .select("id, user_id, status")
      .eq("id", requestId)
      .maybeSingle();
    if (requestError) throw requestError;
    if (!deletionRequest) {
      return jsonResponse({ error: "Deletion request not found" }, 404);
    }
    if (deletionRequest.status !== "Diproses") {
      return jsonResponse(
        { error: "Deletion request must be marked for processing first" },
        409,
      );
    }

    const { count: orderCount, error: orderError } = await serviceClient
      .from("orders")
      .select("id", { count: "exact", head: true })
      .eq("user_id", deletionRequest.user_id);
    if (orderError) throw orderError;
    if ((orderCount ?? 0) > 0) {
      await serviceClient
        .from("account_deletion_requests")
        .update({
          status: "Ditolak",
          admin_note:
            "Akun memiliki riwayat pesanan dan tidak dapat dihapus secara permanen.",
          processed_at: new Date().toISOString(),
          processed_by: adminUser.id,
        })
        .eq("id", requestId);
      return jsonResponse({
        error:
          "Account deletion is blocked because order history must be retained",
      }, 409);
    }

    const { data: profile, error: profileError } = await serviceClient
      .from("profiles")
      .select("avatar_path")
      .eq("id", deletionRequest.user_id)
      .maybeSingle();
    if (profileError) throw profileError;
    const avatarPath =
      typeof profile?.avatar_path === "string"
        ? profile.avatar_path.trim()
        : "";
    if (avatarPath) {
      const { error: avatarError } = await serviceClient.storage
        .from("user-avatars")
        .remove([avatarPath]);
      if (avatarError) throw avatarError;
    }

    const { data: conversation, error: conversationError } = await serviceClient
      .from("support_conversations")
      .select("id")
      .eq("user_id", deletionRequest.user_id)
      .maybeSingle();
    if (conversationError) throw conversationError;
    if (conversation) {
      const { error: messagesError } = await serviceClient
        .from("support_messages")
        .delete()
        .eq("conversation_id", conversation.id);
      if (messagesError) throw messagesError;
      const { error: conversationDeleteError } = await serviceClient
        .from("support_conversations")
        .delete()
        .eq("id", conversation.id);
      if (conversationDeleteError) throw conversationDeleteError;
    }

    const { error: deleteError } = await serviceClient.auth.admin.deleteUser(
      deletionRequest.user_id,
    );
    if (deleteError) throw deleteError;
    return jsonResponse({ status: "Selesai" });
  } catch (error) {
    console.error("Unable to process account deletion", error);
    return jsonResponse({ error: "Unable to process account deletion" }, 500);
  }
});
