<xsl:package name="urn:scope-a" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f">
<xsl:variable name="f:v" select="'A'" visibility="public"/>
<xsl:template name="f:t" visibility="public">A</xsl:template>
<xsl:function name="f:a" visibility="public"><xsl:value-of><xsl:value-of select="$f:v"/>-<xsl:call-template name="f:t"/></xsl:value-of></xsl:function>
</xsl:package>
