# frozen_string_literal: true

module CoordinatorInviting
  extend ActiveSupport::Concern

  included do
    before_action :prepare_coordinator_page, only: %i[index new create]
  end

  def index; end

  def new; end

  def create
    @invitation.assign_attributes(name: params[:name], email: invitee_email, invited_by: current_user)
    return render :new, status: :unprocessable_content unless @invitation.valid?

    @existing_user = find_existing_user
    return handle_existing_user if @existing_user
    return invitation_error('coordinator_invitations.account_changed') if params[:grant_access] == '1'

    finish_invitation
  end

  private

  def find_existing_user
    User.where(email: @invitation.email).first if @invitation.email.present?
  end

  def finish_invitation
    @invitation.save!
    queued = deliver_invitation
    flash[:invitation_link] = { 'id' => @invitation.id.to_s, 'token' => @invitation.token }
    redirect_to polymorphic_path([@invitation.target, @invitation]),
                notice: t(queued ? 'invitations.created_and_queued' : 'invitations.created')
  end

  def prepare_coordinator_page
    @invitation = CoordinatorInvitation.new(venue: @venue, program: @program)
    load_coordinators if action_name == 'index'
    @invitations = CoordinatorInvitation.where(venue_id: @venue&.id, program_id: @program&.id)
                                        .includes(:venue, :program)
                                        .order_by(created_at: :desc)
  end

  def load_coordinators
    target = @invitation.target
    @coordinators = target.memberships.coordinators.includes(:user).to_a
    @contact_failures = GoogleContact.failures(target.is_a?(Venue) ? target.programs : [target])
  end

  def invitee_email
    params[:user_id] ? User.active.find(params.expect(:user_id)).email : params[:email]
  end

  def handle_existing_user
    return invitation_error('coordinator_invitations.inactive') unless @existing_user.active?
    return render :new unless params[:grant_access] == '1' || params[:user_id]

    @invitation.grant_access(@existing_user)
    redirect_to polymorphic_path([@invitation.target, :coordinators]),
                notice: t('coordinator_invitations.granted', role: @invitation.coordinator_label)
  end

  def invitation_error(key)
    @invitation.errors.add(:base, t(key))
    render :new, status: :unprocessable_content
  end

  def deliver_invitation
    return unless @invitation.email.present? && Rails.configuration.x.password_reset_delivery_enabled

    EmailDelivery.enqueue('coordinator_invitation', @invitation, token: @invitation.token,
                                                                 expires_at: @invitation.expires_at)
  rescue EmailDelivery::Unavailable => e
    NewRelic::Agent.notice_error(e)
    flash[:alert] = t('invitations.delivery_failed')
    false
  end
end
