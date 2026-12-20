<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<!-- new-each-time="no": results remembered as with cache="yes" (the node a call built has one identity); maybe and yes: not -->
<xsl:function name="f:f" new-each-time="no" as="xs:string">
<xsl:param name="n" as="xs:integer"/>
<xsl:variable name="e" as="element()"><e><xsl:value-of select="$n"/></e></xsl:variable>
<xsl:sequence select="generate-id($e)"/>
</xsl:function>
<xsl:function name="f:g" new-each-time="yes" as="xs:string">
<xsl:param name="n" as="xs:integer"/>
<xsl:variable name="e" as="element()"><e><xsl:value-of select="$n"/></e></xsl:variable>
<xsl:sequence select="generate-id($e)"/>
</xsl:function>
<xsl:function name="f:h" new-each-time="maybe" as="xs:string">
<xsl:param name="n" as="xs:integer"/>
<xsl:variable name="e" as="element()"><e><xsl:value-of select="$n"/></e></xsl:variable>
<xsl:sequence select="generate-id($e)"/>
</xsl:function>
<xsl:template match="/"><r no="{count(distinct-values((1, 2, 1, 2, 3) ! f:f(.)))}" yes="{count(distinct-values((1, 2, 1, 2, 3) ! f:g(.)))}" maybe="{count(distinct-values((1, 2, 1, 2, 3) ! f:h(.)))}"/></xsl:template>
</xsl:stylesheet>
