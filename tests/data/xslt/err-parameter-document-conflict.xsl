<!-- two parameter documents at one import precedence -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<xsl:output parameter-document="_parameter-document.xml"/>
<xsl:output parameter-document="_parameter-document-cdata.xml"/>
<xsl:template match="/"><o/></xsl:template>
</xsl:stylesheet>
