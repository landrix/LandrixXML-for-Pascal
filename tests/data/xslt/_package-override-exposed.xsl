<xsl:package name="urn:landrix:test:override-exposed" package-version="1.0" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- a variable made public through xsl:expose only, with a constant value -->
<xsl:expose component="variable" names="label" visibility="public"/>
<xsl:expose component="template" names="head" visibility="public"/>
<xsl:variable name="label" as="xs:string" select="'base-label'"/>
<xsl:template name="head"><head l="{$label}"/></xsl:template>
</xsl:package>
