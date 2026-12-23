<xsl:package name="urn:scope-b" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">
<!-- a private variable and a public template of the names in scope-a -->
<xsl:variable name="f:v" select="'B'"/>
<xsl:template name="f:t" visibility="public">B</xsl:template>
<xsl:function name="f:b" visibility="public"><xsl:value-of><xsl:value-of select="$f:v"/>-<xsl:call-template name="f:t"/></xsl:value-of></xsl:function>
</xsl:package>
