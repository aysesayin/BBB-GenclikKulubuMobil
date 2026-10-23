using System.Text.Json;
using GenclikKulubu.Api.Common;
using GenclikKulubu.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GenclikKulubu.Api.Features.Content;

/// <summary>Bildirimler, destek (talep + SSS), anket ve fikir uçları (ContentEndpoints'ten bağlanır).</summary>
public static class ContentSupportEndpoints
{
    private static readonly HashSet<string> Categories = ["earn", "opportunity", "event", "reservation", "announcement"];
    private static readonly HashSet<string> TicketTypes = ["oneri", "sikayet", "talep"];

    public static void MapNotifications(RouteGroupBuilder g)
    {
        // ?cat=earn|opportunity|event|reservation|announcement
        g.MapGet("/", async (string? cat, [AsParameters] Paging paging, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var q = db.Notifications.Where(n => n.UserId == uid);
            if (!string.IsNullOrWhiteSpace(cat))
            {
                if (!Categories.Contains(cat)) throw ApiException.Validation("cat geçersiz", new FieldError("cat", "invalid"));
                q = q.Where(n => n.Category == cat);
            }
            var total = await q.CountAsync();
            var items = await q.OrderByDescending(n => n.CreatedAt).ThenBy(n => n.Id).Skip(paging.Skip).Take(paging.Take).ToListAsync();
            return Ok.Data(new { items = items.Select(NotificationDto.From).ToList() }, paging.Meta(total));
        }).RequireMember();

        g.MapPost("/read-all", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            await db.Notifications.Where(n => n.UserId == uid && n.Unread).ExecuteUpdateAsync(s => s.SetProperty(n => n.Unread, false));
            return Ok.Empty();
        }).RequireMember();
    }

    public static void MapSupport(RouteGroupBuilder g)
    {
        g.MapGet("/tickets", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var items = (await db.SupportTickets.Where(t => t.UserId == uid).ToListAsync()).OrderByDescending(t => t.CreatedAt).ThenBy(t => t.Id);
            return Ok.Data(new { items = items.Select(SupportTicketDto.From).ToList() });
        }).RequireMember();

        // JSON {type, topic, message} ya da çok parçalı (attachment ile) gövde.
        g.MapPost("/tickets", async (HttpRequest req, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            string? type, topic, message, attachment = null;
            if (req.HasFormContentType)
            {
                var form = await req.ReadFormAsync();
                type = form["type"]; topic = form["topic"]; message = form["message"];
                attachment = form.Files.GetFile("attachment")?.FileName; // TODO(varsayım): dosya depolama yok; yalnız ad saklanır
            }
            else
            {
                var body = await req.ReadFromJsonAsync<SupportTicketRequest>() ?? new(null, null, null);
                (type, topic, message) = (body.Type, body.Topic, body.Message);
            }
            type = string.IsNullOrWhiteSpace(type) ? "talep" : type.Trim();
            if (!TicketTypes.Contains(type)) throw ApiException.Validation("Tür: oneri | sikayet | talep", new FieldError("type", "invalid"));
            if (string.IsNullOrWhiteSpace(topic)) throw ApiException.Validation("Konu gerekli", new FieldError("topic", "required"));
            if (string.IsNullOrWhiteSpace(message)) throw ApiException.Validation("Mesaj gerekli", new FieldError("message", "required"));

            var maxNo = (await db.SupportTickets.Select(t => t.Number).ToListAsync()).Select(n => int.TryParse(n, out var v) ? v : 0).DefaultIfEmpty(25000).Max();
            var ticket = new SupportTicket
            {
                Id = $"tck-{maxNo + 1}", Number = (maxNo + 1).ToString(), UserId = uid, Subject = topic.Trim(), Type = type,
                Message = message.Trim(), AttachmentName = attachment, CreatedAt = DateTimeOffset.UtcNow, Status = "received",
            };
            db.SupportTickets.Add(ticket);
            await db.SaveChangesAsync();
            return Ok.Data(SupportTicketDto.From(ticket), message: "Talebin alındı.");
        }).RequireMember().DisableAntiforgery();

        g.MapGet("/faq", async (AppDb db) =>
            Ok.Data(new { items = await db.FaqItems.OrderBy(f => f.Order).Select(f => new FaqItemDto(f.Id, f.Question, f.Answer)).ToListAsync() }));
    }

    public static void MapParticipation(RouteGroupBuilder api)
    {
        // TODO(varsayım): anket/fikir için mobil uç henüz bağlı değil; şekil taslaktır.
        api.MapGet("/surveys", async (AppDb db, CurrentUser me) =>
        {
            var uid = me.Id;
            var answered = uid is null ? new HashSet<string>() : (await db.SurveyAnswers.Where(a => a.UserId == uid).Select(a => a.SurveyId).ToListAsync()).ToHashSet();
            var items = await db.Surveys.Where(s => s.Active && (s.EndsAt == null || s.EndsAt > DateTime.UtcNow)).OrderBy(s => s.Id).ToListAsync();
            return Ok.Data(new { items = items.Where(s => !answered.Contains(s.Id)).Select(s => new SurveyDto(s.Id, s.Title, s.Description, s.Questions, s.Reward, s.EndsAt)).ToList() });
        }).OptionalMember().WithTags("Participation");

        api.MapPost("/surveys/{id}/answers", async (string id, SurveyAnswerRequest req, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            var survey = await db.Surveys.FirstOrDefaultAsync(s => s.Id == id && s.Active) ?? throw ApiException.NotFound("Anket");
            if (await db.SurveyAnswers.AnyAsync(a => a.SurveyId == id && a.UserId == uid)) throw ApiException.Conflict("Bu anketi zaten yanıtladın");
            var answers = req.Answers ?? [];
            var missing = survey.Questions.Where(q => answers.All(a => a.QuestionId != q.Id)).Select(q => q.Id).ToList();
            if (missing.Count > 0) throw ApiException.Validation("Tüm sorular yanıtlanmalı", missing.Select(m => new FieldError(m, "required")).ToArray());
            db.SurveyAnswers.Add(new SurveyAnswer { SurveyId = id, UserId = uid, AnswersJson = JsonSerializer.Serialize(answers, MockReader.Json) });
            await db.SaveChangesAsync();
            return Ok.Data(new { surveyId = id, reward = survey.Reward }, message: "Teşekkürler, yanıtların alındı.");
        }).RequireMember().WithTags("Participation");

        api.MapPost("/ideas", async (IdeaRequest req, AppDb db, CurrentUser me) =>
        {
            var uid = me.Require();
            if (string.IsNullOrWhiteSpace(req.Body)) throw ApiException.Validation("Fikrini yaz", new FieldError("body", "required"));
            var idea = new Idea { UserId = uid, Title = (req.Title ?? "").Trim(), Body = req.Body.Trim(), Category = req.Category };
            db.Ideas.Add(idea);
            await db.SaveChangesAsync();
            return Ok.Data(new { idea.Id, idea.Title, idea.CreatedAt, status = "received" }, message: "Fikrin alındı.");
        }).RequireMember().WithTags("Participation");
    }
}
