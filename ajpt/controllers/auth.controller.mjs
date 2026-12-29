import {Add, GetByIdAndPassword, GetByIdAndPasswordVerified, GenerateToken, RefreshAccessSession, ModifyLastConnexion, SetPasswordReset, CheckResetCode, UpdatePasswordWithCode, SetRegisterVerification, FinalizeAccount, SearchPersonsByText, GetProfileById, DeletePersonById, DeleteOwnAccountTransaction} from '../models/person.mjs'
import { getForgotEmailHtml } from "../templates/forgot_mail_template.mjs";
import { getRegisterEmailHtml } from "../templates/register_mail_template.mjs";
import { getAlreadyRegisteredEmailHtml } from "../templates/already_registered_mail_template.mjs";
import { getWelcomeEmailHtml } from "../templates/welcome_mail_template.mjs";
import {ResponseApi} from "../models/response-api.mjs";
import crypto from 'crypto';
import transporter from '../services/mail_service.mjs';

const getSender = () => '"Gdome" <no-reply@gdome.fr>';

/**
 * Enregistre une nouvelle personne
 * @returns {Promise<unknown>}
 * @constructor
 */
const Register = async (person) => {
    // On extrait explicitement pour être sûr d'avoir les valeurs
    const { pseudo, mail, password } = person;

    if (!pseudo || !mail || !password) {
        return new ResponseApi().InitMissingParameters();
    }

    try {
        const res = await Add(person);
        if (res) {

            const lightUserData = {
                mail: res.mail,
                pseudo: res.pseudo
            };

            // On utilise la variable "mail" extraite plus haut
            RegisterSendMail({ mail: mail }); 
            return new ResponseApi().InitCreated("Compte prêt. Veuillez vérifier vos mails.", lightUserData);
        } else {
            // Ici aussi, on utilise la variable "mail" extraite
            sendAlreadyRegisteredMail(mail); 

            return new ResponseApi().InitCreated("Si ce compte existe, un mail de validation a été envoyé.");
        }
    } catch (e) {
        if(e.code === '23505') return new ResponseApi().InitBadRequest("Ce pseudo est déjà utilisé.");
        console.error(e);
        return new ResponseApi().InitInternalServer(e);
    }
}

/**
 * Fonction interne pour envoyer le mail d'alerte
 */
const sendAlreadyRegisteredMail = async (mail) => {
    // Sécurité : si le mail est manquant, on stoppe tout de suite
    if (!mail) {
        console.error("Erreur : Impossible d'envoyer le mail d'alerte, l'adresse est vide.");
        return;
    }

    try {
        const mailOptions = {
            from: getSender(),
            to: mail, // On s'assure que cette variable contient bien l'email
            subject: 'Tentative d’inscription sur votre compte GDOME App',
            html: getAlreadyRegisteredEmailHtml("ATTENTION") 
        };

        await transporter.sendMail(mailOptions);
        console.log(`✅ Mail d'alerte envoyé à : ${mail}`);
    } catch (error) {
        console.error("Erreur envoi mail compte déjà existant:", error);
    }
};

const RegisterSendMail = async (body) => {
    const { mail } = body;
    if (!mail) return new ResponseApi().InitMissingParameters();

    try {
        const registerCode = Math.floor(100000 + Math.random() * 900000).toString();

        // 1. On tente la mise à jour en BDD
        const user = await SetRegisterVerification(mail, registerCode);

        // 2. Si l'utilisateur existe, on envoie le mail
        if (user) {
            const mailOptions = {
                from: getSender(),
                to: mail,
                subject: 'Activez votre compte GDOME App',
                html: getRegisterEmailHtml(user.mail, registerCode)
            };
            
            // On n'attend pas forcément l'envoi pour répondre OK, 
            // ou on l'attend mais on ne change pas la réponse client.
            await transporter.sendMail(mailOptions);
        }

        // 3. DANS TOUS LES CAS (que l'user existe ou non), on renvoie 200
        // Sauf si une exception a été jetée avant (direction le catch)
        return new ResponseApi().InitOK({ 
            message: "Si ce compte existe, un mail de validation a été envoyé." 
        });

    } catch (error) {
        // SEULEMENT ici on renvoie une 500 car c'est une erreur imprévue
        console.error("Erreur critique Register Mail:", error);
        return new ResponseApi().InitInternalServer("Une erreur technique est survenue.");
    }
};

const RegisterAccount = async (body) => {
    const { pseudo, mail, password, code } = body;

    if (!pseudo || !mail || !password || !code) {
        return new ResponseApi().InitMissingParameters();
    }

    try {
        const updatedUser = await FinalizeAccount(body);

        if (!updatedUser) {
            return new ResponseApi().InitBadRequest("Le code de validation est incorrect ou a expiré.");
        }

        const generated = GenerateToken(updatedUser);
        const accessToken = typeof generated === "string" ? generated : generated?.token;
        const refreshToken = typeof generated === "object" && generated !== null
            ? (generated.refreshToken ?? generated.refresh_token ?? null)
            : null;

        sendWelcomeMail(updatedUser.mail);

        return new ResponseApi().InitOK({
            message: "Compte validé et profil mis à jour avec succès !",
            user: {
                id_person: updatedUser.id_person,
                pseudo: updatedUser.pseudo,
                mail: updatedUser.mail,
                firstname: updatedUser.firstname,
                surname: updatedUser.surname,
                number_phone: updatedUser.number_phone,
                id_role: updatedUser.id_role,
                last_connexion: updatedUser.last_connexion,
                token: accessToken,
                refresh_token: refreshToken
            }
        });

    } catch (error) {
        // Gestion de l'erreur si le nouveau pseudo ou mail est déjà pris (contrainte UNIQUE)
        if (error.code === '23505') {
            return new ResponseApi().InitBadRequest("Ce pseudo ou cet email est déjà utilisé par un autre compte.");
        }

        console.error("Erreur Validation Compte:", error);
        return new ResponseApi().InitInternalServer("Une erreur est survenue lors de la validation.");
    }
};

const sendWelcomeMail = async (mail) => {
    try {
        const mailOptions = {
            from: getSender(),
            to: mail,
            subject: 'Bienvenue chez GDOME - Compte validé !',
            html: getWelcomeEmailHtml(mail)
        };
        await transporter.sendMail(mailOptions);
        console.log(`✅ Mail de bienvenue envoyé à : ${mail}`);
    } catch (error) {
        console.error("Erreur envoi mail de bienvenue:", error);
    }
};

/**
 * Authentification d'un utilisateur
 * @param person Le body contenant pseudo/mail et password
 */
const Authentication = async (person) => {
    if ((person.pseudo == null && person.mail == null) || person.password == null) {
        return new ResponseApi().InitMissingParameters();
    }
    try {
        const res = await GetByIdAndPasswordVerified(person);
        if (!res) {
            return new ResponseApi().InitUnauthorized("This pseudo and password not matching.");
        }
        
        // Enregistre la date de connexion (asynchrone)
        await ModifyLastConnexion(res.pseudo);
        
        // Appelle notre nouvelle logique de double Token
        // tokens vaut désormais : { token: "...", refreshToken: "..." }
        const tokens = GenerateToken(res);
        
        // Construction du nouvel objet data attendu par l'application
        const responseData = {
            id_person: res.id_person,
            pseudo: res.pseudo,
            mail: res.mail,
            firstname: res.firstname,
            surname: res.surname,
            id_role: res.id_role,
            is_verified: res.is_verified,
            token: tokens.token,            // Access Token (court)
            refresh_token: tokens.refreshToken // Refresh Token (long)
        };

        return new ResponseApi().InitOK(responseData);
    } catch (error) {
        console.error(error);
        return new ResponseApi().InitInternalServer(error);
    }
}

/**
 * Reçoit le refresh_token de l'application et renvoie un access token valide
 */
const RefreshToken = async (body) => {
    const { refresh_token } = body;
    if (!refresh_token) return new ResponseApi().InitMissingParameters();

    try {
        const result = await RefreshAccessSession(refresh_token);
        if (!result) {
            return new ResponseApi().InitUnauthorized("Session expirée ou invalide. Veuillez vous reconnecter.");
        }
        
        // Renvoie l'objet { token: "NOUVEAU_TOKEN" } enveloppé dans ta classe ResponseApi
        return new ResponseApi().InitOK(result);
    } catch (error) {
        console.error("Erreur lors du Refresh Token :", error);
        return new ResponseApi().InitInternalServer("Une erreur technique est survenue.");
    }
};

const SendMailForgotPassword = async (body) => {
    const { mail } = body;

    if (!mail) return new ResponseApi().InitMissingParameters();

    try {
        // 1. Génération du code
        const resetCode = Math.floor(100000 + Math.random() * 900000).toString();

        // 2. Appel de la logique DB (Compartimentée)
        const user = await SetPasswordReset(mail, resetCode);
        
        if (!user) {
            // Sécurité : on ne dit pas que le mail n'existe pas
            return new ResponseApi().InitOK({ message: "Si ce compte existe, un mail a été envoyé." });
        }

        // 3. Envoi du mail
        const mailOptions = {
            from: getSender(),
            to: mail,
            subject: 'Réinitialisation de votre mot de passe',
            html: getForgotEmailHtml(user.firstname, resetCode)
        };

        await transporter.sendMail(mailOptions);

        return new ResponseApi().InitOK({ message: "Si ce compte existe, un mail a été envoyé." });

    } catch (error) {
        console.error("Erreur Forgot Password:", error);
        return new ResponseApi().InitInternalServer("Une erreur est survenue.");
    }
};

const ConfimationSimpleForgotPassword = async (body) => {
    const { mail, code } = body;

    if (!mail || !code) {
        return new ResponseApi().InitMissingParameters();
    }

    try {
        const isValid = await CheckResetCode(mail, code);

        if (isValid) {
            return new ResponseApi().InitOK({ 
                valid: true, 
                message: "Code vérifié avec succès." 
            });
        } else {
            return new ResponseApi().InitBadRequest("Le code est invalide ou a expiré.");
        }

    } catch (error) {
        console.error("Erreur Confirmation Code:", error);
        return new ResponseApi().InitInternalServer("Une erreur est survenue lors de la vérification.");
    }
};

const ModificationForgotPassword = async (body) => {
    const { mail, code, password } = body;

    // Contrôles de présence
    if (!mail || !code || !password) {
        return new ResponseApi().InitMissingParameters();
    }

    try {
        // Appel de la fonction de mise à jour
        const updatedUser = await UpdatePasswordWithCode(mail, code, password);

        if (!updatedUser) {
            // Soit le code a expiré entre temps, soit il est faux
            return new ResponseApi().InitBadRequest("Le code est invalide ou a expiré. Veuillez recommencer la procédure.");
        }

        return new ResponseApi().InitOK({ 
            message: "Votre mot de passe a été modifié avec succès. Vous pouvez maintenant vous connecter." 
        });

    } catch (error) {
        console.error("Erreur Modification Password:", error);
        return new ResponseApi().InitInternalServer("Une erreur est survenue lors de la modification du mot de passe.");
    }
};


/**
 * Contrôleur pour l'outil de recherche de personnes
 * On ajoute = {} pour éviter le crash si le body est absent !
 */
const SearchPersons = async (body = {}) => {
    // Si body est indéfini, il prendra {} et searchText vaudra simplement undefined (sans crash !)
    const { searchText } = body;

    try {
        const persons = await SearchPersonsByText(searchText);
        return new ResponseApi().InitOK(persons);
    } catch (error) {
        console.error("Erreur lors de la recherche de personnes :", error);
        return new ResponseApi().InitInternalServer("Une erreur est survenue lors de la recherche.");
    }
};

/**
 * Récupère le profil de la personne connectée
 */
const GetMyProfile = async (id_person) => {
    try {
        const user = await GetProfileById(id_person);
        if (!user) {
            return new ResponseApi().InitBadRequest("Utilisateur non trouvé.");
        }
        return new ResponseApi().InitOK(user);
    } catch (error) {
        console.error("Erreur GetMyProfile :", error);
        return new ResponseApi().InitInternalServer("Erreur lors de la récupération du profil.");
    }
};

/**
 * Contrôleur de suppression d'un utilisateur (Réservé Admin)
 */
const RemoveUser = async (body = {}) => {
    const { id_person_to_delete } = body;

    if (!id_person_to_delete) {
        return new ResponseApi().InitMissingParameters();
    }

    try {
        const isDeleted = await DeletePersonById(id_person_to_delete);
        
        if (!isDeleted) {
            return new ResponseApi().InitBadRequest("L'utilisateur spécifié n'existe pas.");
        }

        return new ResponseApi().InitOK({ message: "Utilisateur supprimé avec succès." });
    } catch (error) {
        console.error("Erreur lors de la suppression de l'utilisateur :", error);
        return new ResponseApi().InitInternalServer("Une erreur technique est survenue.");
    }
};

/**
 * Suppression de son propre compte (sans body)
 * Bloqué si l'utilisateur possède au moins un object_profile
 */
const DeleteMyAccount = async (req) => {
    const id_person = req.data?.id_person;

    if (id_person == null) {
        return new ResponseApi().InitUnauthorized("Non autorisé.");
    }

    try {
        const result = await DeleteOwnAccountTransaction(id_person);

        if (result.status === "HAS_OBJECT_PROFILES") {
            const response = new ResponseApi().InitBadRequest(
                "Impossible de supprimer le compte : supprimez ou détachez d'abord vos profils d'objets."
            );
            response.code = 409;
            response.data = { reason: "HAS_OBJECT_PROFILES", object_profile_count: result.count };
            return response;
        }

        if (result.status === "NOT_FOUND") {
            return new ResponseApi().InitBadRequest("Compte introuvable.");
        }

        return new ResponseApi().InitOK({
            message: "Compte et données associées supprimés avec succès.",
            id_person: result.id_person
        });
    } catch (error) {
        console.error("Erreur DeleteMyAccount :", error);
        return new ResponseApi().InitInternalServer("Erreur technique lors de la suppression du compte.");
    }
};


export {Register, Authentication, RefreshToken, SendMailForgotPassword, ConfimationSimpleForgotPassword, ModificationForgotPassword, RegisterSendMail, RegisterAccount, SearchPersons, GetMyProfile, RemoveUser, DeleteMyAccount}