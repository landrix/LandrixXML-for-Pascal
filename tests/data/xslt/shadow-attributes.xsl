<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- shadow attributes: static value templates in place of an attribute of an XSLT element (the attribute itself ignored, also when its value is invalid); on a literal result element an ordinary attribute -->
<xsl:variable name="ns" static="yes" select="'urn:one'"/>
<xsl:variable name="what" static="yes" select="'e'"/>
<xsl:variable name="yes" static="yes" select="'yes'"/>
<xsl:variable name="data">
<e xmlns="urn:one">1</e><e xmlns="urn:two">2</e><f>3</f>
</xsl:variable>
<xsl:variable name="late" _static="{$yes}" select="'late'"/>
<xsl:template match="/">
<r _x="{$what}" plain="{{x}}">
<one><xsl:value-of _select="$data/*:{$what}" select="(bad"/></one>
<two _xpath-default-namespace="{$ns}"><xsl:value-of select="$data/e"/></two>
<three><xsl:value-of select="$data/*" _separator="{'-'}" separator="+"/></three>
<seven><xsl:value-of _select="'{{}}'"/></seven>
<six><xsl:value-of _xpath-default-namespace="{$ns}" select="$data/e"/></six>
<four _use-when="false()"><xsl:value-of _use-when="{if ($late = 'late') then 'true()' else 'false()'}" select="$late"/></four>
<xsl:call-template _name="named-{$what}"/>
</r>
</xsl:template>
<xsl:template name="named-e" _use-when="{'true()'}"><five/></xsl:template>
</xsl:stylesheet>
