<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- inherit-namespaces is ignored where it does not count: a user-defined
     data element, an XSLT element in forwards compatible processing -->
<t:data xmlns:t="urn:t" xsl:inherit-namespaces="false"/>
<t:data2 xmlns:t="urn:t" xsl:inherit-namespaces="no"><t:x xsl:inherit-namespaces="maybe"/></t:data2>
<xsl:template match="/"><out><xsl:if version="4.0" test="true()" inherit-namespaces="false"><ok/></xsl:if><xsl:if version="4.0" test="true()" inherit-namespaces="maybe"><ok2/></xsl:if></out></xsl:template>
</xsl:stylesheet>
