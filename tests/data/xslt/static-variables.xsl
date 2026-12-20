<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- static variables and parameters: evaluated in stylesheet tree order for use-when, shadow attributes and later static variables, and again as globals at run time -->
<xsl:param name="mode" static="yes" select="'long'"/>
<xsl:param name="count" static="yes" as="xs:integer" select="2"/>
<xsl:variable name="twice" static="true" select="$count * 2"/>
<xsl:variable name="names" static="1" select="('a', 'b', 'c')[position() le $twice]"/>
<xsl:variable name="ordinary" select="'run time'"/>
<xsl:param name="empty" static="yes"/>
<xsl:param name="none" static="yes" as="xs:string*"/>
<xsl:variable name="double" static="yes" select="function($x) { $x * 2 }"/>
<xsl:variable name="four" static="yes" select="$double(2)"/>
<xsl:variable name="tree" static="yes" select="parse-xml('&lt;t>&lt;e>1&lt;/e>&lt;e>2&lt;/e>&lt;/t>')"/>
<xsl:variable name="leaves" static="yes" select="count($tree//e)"/>
<xsl:include href="_static-included.xsl"/>
<xsl:template match="/" use-when="$mode = 'long'">
<r mode="{$mode}" count="{$count}" twice="{$twice}" names="{$names}" ordinary="{$ordinary}" empty="[{$empty}]" none="{count($none)}" four="{$four}" double="{$double(21)}" leaves="{$leaves}" tree="{count($tree//e)}" included="{$included}" after="{$after-include}">
<xsl:if test="true()" use-when="$included = 'yes'"><kept/></xsl:if>
<xsl:if test="true()" use-when="$included = 'no'"><dropped/></xsl:if>
</r>
</xsl:template>
<xsl:template match="/" use-when="$mode != 'long'"><short/></xsl:template>
<xsl:variable name="after-include" static="yes" select="$included || '!'"/>
</xsl:stylesheet>
